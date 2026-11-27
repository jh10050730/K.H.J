"""Create or inspect the backend schema without a migration history."""
import argparse
import json
import os
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from sqlalchemy import URL, create_engine, inspect
from sqlalchemy.dialects import mysql
from sqlalchemy.schema import CreateIndex, CreateTable
import config  # noqa: F401 -- load environment
import models  # noqa: F401 -- register all models
from database.base import Base


def schema_engine():
    supplied = os.getenv("SCHEMA_DATABASE_URL")
    if supplied:
        return create_engine(supplied, hide_parameters=True)
    credentials = ROOT / ".local" / "mysql-admin.json"
    if not credentials.exists():
        raise SystemExit("Set SCHEMA_DATABASE_URL or run scripts/local_mysql.py setup.")
    password = json.loads(credentials.read_text(encoding="utf-8"))["password"]
    url = URL.create("mysql+pymysql", username="root", password=password,
                     host="127.0.0.1", port=3307, database="jhy_development")
    return create_engine(url, hide_parameters=True)


def check_schema(connection):
    inspector = inspect(connection)
    expected_tables = Base.metadata.tables
    actual_tables = set(inspector.get_table_names())
    if set(expected_tables) != actual_tables:
        missing = sorted(set(expected_tables) - actual_tables)
        extra = sorted(actual_tables - set(expected_tables))
        raise SystemExit(f"Schema mismatch. Missing tables: {missing}. Additional tables: {extra}.")
    for name, table in expected_tables.items():
        columns = {column["name"]: column for column in inspector.get_columns(name)}
        expected_columns = {column.name: column for column in table.columns}
        if columns.keys() != expected_columns.keys():
            raise SystemExit(f"Column mismatch: {name}.")
        if any(columns[column.name]["nullable"] != column.nullable for column in table.columns):
            raise SystemExit(f"Column nullability mismatch: {name}.")
        if inspector.get_pk_constraint(name)["constrained_columns"] != list(table.primary_key.columns.keys()):
            raise SystemExit(f"Primary key mismatch: {name}.")
        actual_fks = {
            (tuple(fk["constrained_columns"]), fk["referred_table"], tuple(fk["referred_columns"]),
             fk.get("options", {}).get("ondelete"))
            for fk in inspector.get_foreign_keys(name)
        }
        expected_fks = {
            (tuple(fk.column_keys), fk.referred_table.name,
             tuple(element.column.name for element in fk.elements), fk.ondelete)
            for fk in table.foreign_key_constraints
        }
        if actual_fks != expected_fks:
            raise SystemExit(f"Foreign key mismatch: {name}.")
    print(f"Schema verified: {len(actual_tables)} tables.")


def write_schema_sql():
    dialect = mysql.dialect()
    statements = []
    for table in Base.metadata.sorted_tables:
        statements.append(str(CreateTable(table).compile(dialect=dialect)).strip())
        for index in sorted(table.indexes, key=lambda item: item.name):
            statements.append(str(CreateIndex(index).compile(dialect=dialect)).strip())
    sql = ";\n\n".join(statements) + ";\n"
    sql = "\n".join(line.rstrip() for line in sql.splitlines()) + "\n"
    (ROOT / "database" / "schema.sql").write_text(sql, encoding="utf-8")
    print("Wrote database/schema.sql")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("init", "check", "sql"))
    args = parser.parse_args()
    if args.action == "sql":
        write_schema_sql()
        return

    engine = schema_engine()
    try:
        with engine.begin() as connection:
            if args.action == "init" and not inspect(connection).get_table_names():
                Base.metadata.create_all(connection)
            check_schema(connection)
    finally:
        engine.dispose()


if __name__ == "__main__":
    main()
