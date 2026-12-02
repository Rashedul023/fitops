-- One PostgreSQL server, one database + one user per service.
-- A service can only open its own database (no shared tables between services).
-- LOCAL DEVELOPMENT PASSWORDS ONLY. DEV/PROD use Kubernetes Secrets.

CREATE USER members_user PASSWORD 'members_dev_pw';
CREATE DATABASE members_db OWNER members_user;
REVOKE ALL ON DATABASE members_db FROM PUBLIC;

CREATE USER billing_user PASSWORD 'billing_dev_pw';
CREATE DATABASE billing_db OWNER billing_user;
REVOKE ALL ON DATABASE billing_db FROM PUBLIC;

CREATE USER classes_user PASSWORD 'classes_dev_pw';
CREATE DATABASE classes_db OWNER classes_user;
REVOKE ALL ON DATABASE classes_db FROM PUBLIC;
