"""Admin permissions. An admin can only use the areas they have been granted."""

PERMISSIONS: dict[str, str] = {
    "view_reports": "View dashboard statistics and reports",
    "manage_users": "View, search and activate/deactivate users",
    "manage_admins": "Create admins and change admin permissions",
    "manage_messages": "Read and handle contact messages",
    "moderate_ratings": "Review ratings and hide abusive ones",
    "manage_rides": "Monitor live rides, handle SOS alerts, and intervene in emergencies",
    "manage_finance": "Manage driver wallets, payouts, and payment transactions",
    "manage_pricing": "Configure vehicle rate cards, dynamic pricing caps, holidays, and overrides",
    "manage_disputes": "Investigate and resolve rider/driver trip disputes",
}

ALL_PERMISSIONS = list(PERMISSIONS)
