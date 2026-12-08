#!/bin/sh
# Runs once, only when the PostgreSQL volume is empty (first start).
# One database and one user per service; the passwords come from the Secret fitops-secrets.
set -e
psql -v ON_ERROR_STOP=1 --username postgres <<SQL
CREATE USER members_user PASSWORD '${MEMBERS_DB_PASSWORD}';
CREATE DATABASE members_db OWNER members_user;
REVOKE ALL ON DATABASE members_db FROM PUBLIC;

CREATE USER billing_user PASSWORD '${BILLING_DB_PASSWORD}';
CREATE DATABASE billing_db OWNER billing_user;
REVOKE ALL ON DATABASE billing_db FROM PUBLIC;

CREATE USER classes_user PASSWORD '${CLASSES_DB_PASSWORD}';
CREATE DATABASE classes_db OWNER classes_user;
REVOKE ALL ON DATABASE classes_db FROM PUBLIC;
SQL
