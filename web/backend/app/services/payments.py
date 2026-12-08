"""Payment gateway sandbox adapters, wallet helpers, and idempotent transaction ledger."""

from __future__ import annotations

import hashlib
import hmac
import secrets
from typing import Protocol

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from ..config import get_settings
from ..database import with_row_lock
from ..models import DriverWallet, RiderWallet, Transaction
from .serialize import aware


class PaymentGatewayAdapter(Protocol):
    name: str

    def initiate(self, amount: int, reference: str, user_id: int, purpose: str) -> dict: ...


class SSLCommerzSandboxAdapter:
    name = "sslcommerz"

    def initiate(self, amount: int, reference: str, user_id: int, purpose: str) -> dict:
        gw_ref = f"sslc_sbx_{secrets.token_hex(8)}"
        return {
            "gateway": self.name,
            "gateway_ref": gw_ref,
            "checkout_url": f"https://sandbox.sslcommerz.com/gwprocess/v4/api.php?tran_id={gw_ref}&amt={amount}",
            "reference": reference,
            "user_id": user_id,
            "purpose": purpose,
            "status": "pending",
        }


class BkashSandboxAdapter:
    name = "bkash"

    def initiate(self, amount: int, reference: str, user_id: int, purpose: str) -> dict:
        gw_ref = f"bkash_sbx_{secrets.token_hex(8)}"
        return {
            "gateway": self.name,
            "gateway_ref": gw_ref,
            "checkout_url": f"https://tokenized.sandbox.bka.sh/v1.2.0-beta/checkout/payment/{gw_ref}?amount={amount}",
            "reference": reference,
            "user_id": user_id,
            "purpose": purpose,
            "status": "pending",
        }


GATEWAY_ADAPTERS: dict[str, PaymentGatewayAdapter] = {
    "sslcommerz": SSLCommerzSandboxAdapter(),
    "bkash": BkashSandboxAdapter(),
}


def get_gateway_adapter(gateway: str) -> PaymentGatewayAdapter:
    adapter = GATEWAY_ADAPTERS.get(gateway)
    if adapter is None:
        raise ValueError(f"Unsupported payment gateway: {gateway}")
    return adapter


def sign_webhook(idempotency_key: str, amount: int, status: str) -> str:
    """Compute HMAC-SHA256 webhook signature using the app secret key."""
    secret = get_settings().secret_key.encode("utf-8")
    msg = f"{idempotency_key}:{amount}:{status}".encode("utf-8")
    return hmac.new(secret, msg, hashlib.sha256).hexdigest()


def verify_webhook_signature(idempotency_key: str, amount: int, status: str, signature: str | None) -> bool:
    if not signature:
        return False
    expected = sign_webhook(idempotency_key, amount, status)
    return hmac.compare_digest(expected, signature)


async def get_or_create_driver_wallet(db: AsyncSession, driver_id: int, *, lock: bool = False) -> DriverWallet:
    stmt = select(DriverWallet).where(DriverWallet.driver_id == driver_id)
    if lock:
        stmt = with_row_lock(stmt, db)
    wallet = await db.scalar(stmt)
    if wallet is None:
        wallet = DriverWallet(driver_id=driver_id, balance=0, credit_limit=-1500)
        db.add(wallet)
        await db.flush()
    return wallet


async def get_or_create_rider_wallet(db: AsyncSession, rider_id: int, *, lock: bool = False) -> RiderWallet:
    stmt = select(RiderWallet).where(RiderWallet.rider_id == rider_id)
    if lock:
        stmt = with_row_lock(stmt, db)
    wallet = await db.scalar(stmt)
    if wallet is None:
        wallet = RiderWallet(rider_id=rider_id, balance=0)
        db.add(wallet)
        await db.flush()
    return wallet


def transaction_out(tx: Transaction) -> dict:
    return {
        "id": tx.id,
        "idempotency_key": tx.idempotency_key,
        "user_id": tx.user_id,
        "booking_id": tx.booking_id,
        "rental_id": tx.rental_id,
        "wallet_type": tx.wallet_type,
        "tx_type": tx.tx_type,
        "amount": tx.amount,
        "balance_after": tx.balance_after,
        "gateway": tx.gateway,
        "gateway_ref": tx.gateway_ref,
        "status": tx.status,
        "meta": tx.meta,
        "created_at": aware(tx.created_at),
    }


def driver_wallet_summary(wallet: DriverWallet) -> dict:
    is_blocked = wallet.balance <= wallet.credit_limit
    available_credit = max(0, wallet.balance - wallet.credit_limit)
    return {
        "driver_id": wallet.driver_id,
        "balance": wallet.balance,
        "credit_limit": wallet.credit_limit,
        "is_blocked_for_cash": is_blocked,
        "available_credit": available_credit,
        "total_earned": wallet.total_earned,
        "total_commission_paid": wallet.total_commission_paid,
        "updated_at": aware(wallet.updated_at),
    }
