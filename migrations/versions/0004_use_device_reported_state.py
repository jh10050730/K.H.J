"""Use device-reported status and remove retired server features.

Revision ID: 0004
Revises: 0003
"""

import sqlalchemy as sa
from alembic import op

revision = "0004"
down_revision = "0003"
branch_labels = None
depends_on = None


def upgrade() -> None:
    offline = op.get_context().as_sql
    inspector = None if offline else sa.inspect(op.get_bind())
    columns = {} if offline else {
        table: {column["name"] for column in inspector.get_columns(table)}
        for table in inspector.get_table_names()
    }

    op.alter_column("state", "state", existing_type=sa.String(9), type_=sa.String(16),
                    existing_nullable=False, existing_server_default="not_used")
    for column in (
        sa.Column("elapsed_seconds", sa.Integer(), nullable=True),
        sa.Column("remaining_seconds", sa.Integer(), nullable=True),
        sa.Column("progress", sa.Double(), nullable=True),
        sa.Column("sensor_error", sa.String(255), nullable=True),
    ):
        if offline or column.name not in columns["state"]:
            op.add_column("state", column)

    if offline or "device_runtime" in columns:
        state = sa.table("state", sa.column("device_id"), sa.column("sensor_error"))
        runtime = sa.table("device_runtime", sa.column("device_id"), sa.column("sensor_error"))
        error = sa.select(runtime.c.sensor_error).where(runtime.c.device_id == state.c.device_id).scalar_subquery()
        op.execute(state.update().where(state.c.sensor_error.is_(None)).values(sensor_error=error))

    if offline:
        op.drop_constraint("notification_ibfk_1", "notification", type_="foreignkey")
    else:
        for foreign_key in inspector.get_foreign_keys("notification"):
            if foreign_key["constrained_columns"] == ["cycle_id"]:
                op.drop_constraint(foreign_key["name"], "notification", type_="foreignkey")
    if offline or "cycle_id" in columns["notification"]:
        op.drop_column("notification", "cycle_id")

    for table, retired_columns in (
        ("session", ("password_verified_at",)),
        ("user_settings", ("theme", "vibration_enabled", "uncollected")),
    ):
        for column in retired_columns:
            if offline or column in columns[table]:
                op.drop_column(table, column)

    for table in ("cycle_user", "telemetry_event", "device_credential", "device_runtime", "drying_cycle", "login_attempt"):
        if offline or table in columns:
            op.drop_table(table)


def downgrade() -> None:
    raise RuntimeError("Restore the backup created before removing the retired tables.")
