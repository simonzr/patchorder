-- Runs once, when the Postgres volume is created (docker-entrypoint-initdb.d).
-- One instance, one database per consumer (see ADR-0002).
-- `patchorder` itself is created by POSTGRES_DB.

CREATE DATABASE litellm;

\connect patchorder
CREATE EXTENSION IF NOT EXISTS vector;
