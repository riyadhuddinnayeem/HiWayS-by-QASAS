import os
import secrets
from typing import Literal

from fastapi import APIRouter, Depends, Header, HTTPException, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db, with_row_lock
from ..deps import get_current_user, require_driver
from ..models import Booking, DriverVehicle, RentalBooking, Ride, Transaction, User
from ..services.payments import (
    driver_wallet_summary,
    get_gateway_adapter,
    get_or_create_driver_wallet,
    get_or_create_rider_wallet,
    transaction_out,
    verify_webhook_signature,
)
from ..services.serialize import aware, first_name

router = APIRouter(tags=["payments"])


class PaymentInitiateIn(BaseModel):
    gateway: Literal["sslcommerz", "bkash"] = "bkash"
    amount: int = Field(gt=0, le=500000)
    booking_id: int | None = None
    rental_id: int | None = None
    purpose: Literal["booking_payment", "rental_payment", "wallet_topup"] = "booking_payment"
    idempotency_key: str | None = Field(default=None, max_length=128)


class PaymentWebhookIn(BaseModel):
    idempotency_key: str = Field(min_length=4, max_length=128)
    gateway: Literal["sslcommerz", "bkash"]
    gateway_ref: str = Field(min_length=2, max_length=128)
    user_id: int
    wallet_type: Literal["driver", "rider", "platform"] = "platform"
    tx_type: str = Field(min_length=2, max_length=32)
    amount: int = Field(gt=0, le=500000)
    status: Literal["completed", "failed"] = "completed"
    booking_id: int | None = None
    rental_id: int | None = None
    signature: str | None = None


class DriverTopupIn(BaseModel):
    amount: int = Field(gt=0, le=500000)
    gateway: Literal["sslcommerz", "bkash"] = "bkash"
    idempotency_key: str | None = Field(default=None, max_length=128)
    auto_confirm_sandbox: bool = False


class PayoutRequestIn(BaseModel):
    amount: int = Field(gt=0, le=500000)
    gateway: Literal["bkash", "sslcommerz"] = "bkash"
    account_number: str = Field(min_length=6, max_length=64)
    idempotency_key: str | None = Field(default=None, max_length=128)


@router.post("/api/payments/initiate", status_code=status.HTTP_201_CREATED)
async def initiate_online_payment(
    body: PaymentInitiateIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    idem_key = body.idempotency_key or f"init_{user.id}_{secrets.token_hex(10)}"
    existing = await db.scalar(select(Transaction).where(Transaction.idempotency_key == idem_key))
    if existing is not None:
        if existing.user_id != user.id:
            raise HTTPException(status.HTTP_409_CONFLICT, "Idempotency key already used")
        return {"idempotent_replay": True, "transaction": transaction_out(existing)}

    if body.booking_id is not None:
        bk = await db.get(Booking, body.booking_id)
        if bk is None:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Booking not found")
        if bk.passenger_id != user.id:
            raise HTTPException(status.HTTP_403_FORBIDDEN, "Not allowed to pay for another user's booking")

    if body.rental_id is not None:
        rt = await db.get(RentalBooking, body.rental_id)
        if rt is None:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "Rental booking not found")
        if rt.rider_id != user.id:
            raise HTTPException(status.HTTP_403_FORBIDDEN, "Not allowed to pay for another user's rental")

    adapter = get_gateway_adapter(body.gateway)
    wallet_type = "driver" if body.purpose == "wallet_topup" else "platform"
    tx_type = "wallet_topup" if body.purpose == "wallet_topup" else (
        "rental_payment" if body.purpose == "rental_payment" else "ride_online_credit"
    )
    gw = adapter.initiate(body.amount, idem_key, user.id, body.purpose)

    tx = Transaction(
        idempotency_key=idem_key,
        user_id=user.id,
        booking_id=body.booking_id,
        rental_id=body.rental_id,
        wallet_type=wallet_type,
        tx_type=tx_type,
        amount=body.amount,
        gateway=body.gateway,
        gateway_ref=gw["gateway_ref"],
        status="pending",
        meta={"checkout_url": gw["checkout_url"], "purpose": body.purpose},
    )
    db.add(tx)
    await db.commit()
    await db.refresh(tx)
    return {
        "checkout_url": gw["checkout_url"],
        "gateway": body.gateway,
        "gateway_ref": gw["gateway_ref"],
        "idempotency_key": idem_key,
        "transaction": transaction_out(tx),
    }


@router.post("/api/payments/webhook")
async def payment_webhook(
    body: PaymentWebhookIn,
    x_webhook_signature: str | None = Header(default=None, alias="X-Webhook-Signature"),
    db: AsyncSession = Depends(get_db),
):
    """Server-to-server IPN webhook with HMAC signature + strict idempotency_key verification."""
    sig = x_webhook_signature or body.signature
    if not verify_webhook_signature(body.idempotency_key, body.amount, body.status, sig):
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Invalid webhook signature")

    existing = await db.scalar(
        with_row_lock(select(Transaction).where(Transaction.idempotency_key == body.idempotency_key), db)
    )
    if existing is not None and existing.status == "completed":
        return {"ok": True, "idempotent_replay": True, "transaction": transaction_out(existing)}

    balance_after: int | None = None
    if body.status == "completed":
        if body.wallet_type == "driver":
            w = await get_or_create_driver_wallet(db, body.user_id, lock=True)
            w.balance += body.amount
            if body.tx_type == "wallet_topup":
                w.total_commission_paid += body.amount
            elif body.tx_type == "ride_online_credit":
                w.total_earned += body.amount
            balance_after = w.balance
        elif body.wallet_type == "rider":
            w = await get_or_create_rider_wallet(db, body.user_id, lock=True)
            w.balance += body.amount
            balance_after = w.balance

        if body.booking_id is not None:
            bk = await db.get(Booking, body.booking_id)
            if bk is not None:
                bk.payment_status = "paid"
        if body.rental_id is not None:
            rt = await db.get(RentalBooking, body.rental_id)
            if rt is not None:
                rt.payment_status = "paid"

    if existing is not None:
        existing.status = body.status
        existing.gateway_ref = body.gateway_ref
        existing.balance_after = balance_after
        tx = existing
    else:
        tx = Transaction(
            idempotency_key=body.idempotency_key,
            user_id=body.user_id,
            booking_id=body.booking_id,
            rental_id=body.rental_id,
            wallet_type=body.wallet_type,
            tx_type=body.tx_type,
            amount=body.amount,
            balance_after=balance_after,
            gateway=body.gateway,
            gateway_ref=body.gateway_ref,
            status=body.status,
            meta={"source": "webhook"},
        )
        db.add(tx)

    await db.commit()
    await db.refresh(tx)
    return {"ok": True, "idempotent_replay": False, "transaction": transaction_out(tx)}


@router.get("/api/wallet/rider")
async def get_rider_wallet(
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    wallet = await get_or_create_rider_wallet(db, user.id)
    await db.commit()
    txs = (
        await db.scalars(
            select(Transaction)
            .where(Transaction.user_id == user.id, Transaction.wallet_type == "rider")
            .order_by(Transaction.created_at.desc(), Transaction.id.desc())
            .limit(100)
        )
    ).all()
    shared_savings_total = sum(t.amount for t in txs if t.tx_type == "rider_split_refund" and t.status == "completed")
    return {
        "rider_id": wallet.rider_id,
        "balance": wallet.balance,
        "shared_savings_total": shared_savings_total,
        "updated_at": aware(wallet.updated_at),
        "transactions": [transaction_out(t) for t in txs],
    }


@router.post("/api/wallet/rider/withdraw", status_code=status.HTTP_201_CREATED)
async def request_rider_withdrawal(
    body: PayoutRequestIn,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    idem_key = body.idempotency_key or f"rider_wd_{user.id}_{secrets.token_hex(8)}"
    existing = await db.scalar(select(Transaction).where(Transaction.idempotency_key == idem_key))
    if existing is not None:
        if existing.user_id != user.id:
            raise HTTPException(status.HTTP_409_CONFLICT, "Idempotency key already used")
        return {"idempotent_replay": True, "transaction": transaction_out(existing)}

    wallet = await get_or_create_rider_wallet(db, user.id, lock=True)
    if wallet.balance < body.amount:
        raise HTTPException(status.HTTP_409_CONFLICT, "Insufficient Rider Wallet balance for withdrawal")

    wallet.balance -= body.amount
    tx = Transaction(
        idempotency_key=idem_key,
        user_id=user.id,
        wallet_type="rider",
        tx_type="payout_request",
        amount=-body.amount,
        balance_after=wallet.balance,
        gateway=body.gateway,
        status="pending",
        meta={"account_number": body.account_number},
    )
    db.add(tx)
    await db.commit()
    await db.refresh(tx)
    return {"balance": wallet.balance, "transaction": transaction_out(tx)}


@router.get("/api/wallet/driver")
async def get_driver_wallet(
    driver: User = Depends(require_driver),
    db: AsyncSession = Depends(get_db),
):
    wallet = await get_or_create_driver_wallet(db, driver.id)
    await db.commit()
    txs = (
        await db.scalars(
            select(Transaction)
            .where(Transaction.user_id == driver.id, Transaction.wallet_type == "driver")
            .order_by(Transaction.created_at.desc(), Transaction.id.desc())
            .limit(100)
        )
    ).all()
    return {
        **driver_wallet_summary(wallet),
        "commission_ledger": [transaction_out(t) for t in txs],
    }


@router.post("/api/wallet/driver/topup", status_code=status.HTTP_201_CREATED)
async def driver_wallet_topup(
    body: DriverTopupIn,
    driver: User = Depends(require_driver),
    db: AsyncSession = Depends(get_db),
):
    if body.auto_confirm_sandbox and os.getenv("PAYMENT_GATEWAY", "sandbox").lower() != "sandbox":
        raise HTTPException(
            status.HTTP_403_FORBIDDEN,
            "Sandbox auto-confirm is only allowed when PAYMENT_GATEWAY=sandbox",
        )

    idem_key = body.idempotency_key or f"drv_topup_{driver.id}_{secrets.token_hex(8)}"
    existing = await db.scalar(select(Transaction).where(Transaction.idempotency_key == idem_key))
    if existing is not None:
        if existing.user_id != driver.id:
            raise HTTPException(status.HTTP_409_CONFLICT, "Idempotency key already used")
        wallet = await get_or_create_driver_wallet(db, driver.id)
        return {
            "idempotent_replay": True,
            "wallet": driver_wallet_summary(wallet),
            "transaction": transaction_out(existing),
        }

    adapter = get_gateway_adapter(body.gateway)
    gw = adapter.initiate(body.amount, idem_key, driver.id, "wallet_topup")
    wallet = await get_or_create_driver_wallet(db, driver.id, lock=True)

    if body.auto_confirm_sandbox:
        wallet.balance += body.amount
        wallet.total_commission_paid += body.amount
        tx = Transaction(
            idempotency_key=idem_key,
            user_id=driver.id,
            wallet_type="driver",
            tx_type="wallet_topup",
            amount=body.amount,
            balance_after=wallet.balance,
            gateway=body.gateway,
            gateway_ref=gw["gateway_ref"],
            status="completed",
            meta={"checkout_url": gw["checkout_url"], "sandbox_auto_confirmed": True},
        )
    else:
        tx = Transaction(
            idempotency_key=idem_key,
            user_id=driver.id,
            wallet_type="driver",
            tx_type="wallet_topup",
            amount=body.amount,
            balance_after=wallet.balance,
            gateway=body.gateway,
            gateway_ref=gw["gateway_ref"],
            status="pending",
            meta={"checkout_url": gw["checkout_url"]},
        )

    db.add(tx)
    await db.commit()
    await db.refresh(tx)
    await db.refresh(wallet)
    return {
        "checkout_url": gw["checkout_url"],
        "idempotency_key": idem_key,
        "wallet": driver_wallet_summary(wallet),
        "transaction": transaction_out(tx),
    }


@router.post("/api/wallet/driver/payout", status_code=status.HTTP_201_CREATED)
async def request_driver_payout(
    body: PayoutRequestIn,
    driver: User = Depends(require_driver),
    db: AsyncSession = Depends(get_db),
):
    idem_key = body.idempotency_key or f"drv_payout_{driver.id}_{secrets.token_hex(8)}"
    existing = await db.scalar(select(Transaction).where(Transaction.idempotency_key == idem_key))
    if existing is not None:
        if existing.user_id != driver.id:
            raise HTTPException(status.HTTP_409_CONFLICT, "Idempotency key already used")
        return {"idempotent_replay": True, "transaction": transaction_out(existing)}

    wallet = await get_or_create_driver_wallet(db, driver.id, lock=True)
    if wallet.balance < body.amount:
        raise HTTPException(status.HTTP_409_CONFLICT, "Insufficient Driver Wallet balance for payout")

    wallet.balance -= body.amount
    tx = Transaction(
        idempotency_key=idem_key,
        user_id=driver.id,
        wallet_type="driver",
        tx_type="payout_request",
        amount=-body.amount,
        balance_after=wallet.balance,
        gateway=body.gateway,
        status="pending",
        meta={"account_number": body.account_number},
    )
    db.add(tx)
    await db.commit()
    await db.refresh(tx)
    await db.refresh(wallet)
    return {"wallet": driver_wallet_summary(wallet), "transaction": transaction_out(tx)}


@router.get("/api/payments/transactions")
async def list_my_transactions(
    wallet_type: str | None = Query(default=None, pattern="^(driver|rider|platform)$"),
    tx_type: str | None = None,
    tx_status: str | None = Query(default=None, alias="status", pattern="^(pending|completed|failed|rejected)$"),
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    stmt = select(Transaction).where(Transaction.user_id == user.id)
    if wallet_type:
        stmt = stmt.where(Transaction.wallet_type == wallet_type)
    if tx_type:
        stmt = stmt.where(Transaction.tx_type == tx_type)
    if tx_status:
        stmt = stmt.where(Transaction.status == tx_status)
    rows = (await db.scalars(stmt.order_by(Transaction.created_at.desc(), Transaction.id.desc()).limit(200))).all()
    return [transaction_out(t) for t in rows]


@router.get("/api/bookings/{booking_id}/receipt")
async def get_booking_receipt(
    booking_id: int,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """Itemized digital receipt for a booking."""
    booking = await db.get(Booking, booking_id)
    if booking is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Booking not found")
    ride = await db.get(Ride, booking.ride_id)
    if ride is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Ride not found")

    is_finance_admin = user.is_admin and "manage_finance" in (user.permissions or [])
    if user.id not in (booking.passenger_id, ride.driver_id) and not is_finance_admin:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Not allowed to view this receipt")

    passenger = await db.get(User, booking.passenger_id)
    driver = await db.get(User, ride.driver_id)
    vehicle = await db.scalar(select(DriverVehicle).where(DriverVehicle.driver_id == ride.driver_id))
    txs = (
        await db.scalars(
            select(Transaction)
            .where(Transaction.booking_id == booking.id)
            .order_by(Transaction.created_at.asc(), Transaction.id.asc())
        )
    ).all()

    charged = booking.final_fare if booking.final_fare is not None else booking.agreed_fare
    return {
        "receipt_number": f"HWS-{booking.id:06d}",
        "booking_id": booking.id,
        "ride_id": ride.id,
        "status": booking.status,
        "category": ride.category,
        "seats": booking.seats,
        "contracted_km": booking.contracted_km,
        "agreed_fare": booking.agreed_fare,
        "final_fare": charged,
        "rider_wallet_credit": booking.rider_wallet_credit,
        "platform_commission": booking.platform_commission,
        "driver_net": booking.driver_net,
        "payment_method": booking.payment_method,
        "payment_status": booking.payment_status,
        "fare_detail": booking.fare_detail,
        "pickup": {"lat": booking.pickup_lat, "lng": booking.pickup_lng},
        "dropoff": {"lat": booking.drop_lat, "lng": booking.drop_lng},
        "board_time": aware(booking.board_time),
        "alight_time": aware(booking.alight_time),
        "passenger": {"id": passenger.id, "first_name": first_name(passenger)} if passenger else None,
        "driver": {
            "id": driver.id,
            "first_name": first_name(driver),
            "vehicle": {"model": vehicle.model, "plate": vehicle.plate, "category": vehicle.category}
            if vehicle
            else None,
        }
        if driver
        else None,
        "transactions": [transaction_out(t) for t in txs],
        "issued_at": aware(booking.alight_time) or aware(booking.created_at),
    }
