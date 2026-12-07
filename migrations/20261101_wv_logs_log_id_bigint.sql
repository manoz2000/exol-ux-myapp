-- Migration: 20261101_wv_logs_log_id_bigint.sql

-- One long-lived database has used 82% of the int4 range for log_id. Deleting old logs frees no ids,
-- so the column and its sequence move to bigint. This rewrites the table, which holds 14 days of rows.
ALTER TABLE wv_logs ALTER COLUMN log_id TYPE bigint;

-- Find the sequence through the column default, not by name: schemas on one database can share a
-- sequence that lives in another schema. A role that does not own it cannot widen it, and that must
-- not stop boot: the owner's own run of this migration widens it.
DO $$
DECLARE
    log_id_sequence regclass;
BEGIN
    SELECT dep.refobjid::regclass
      INTO log_id_sequence
      FROM pg_attrdef def
      JOIN pg_attribute att ON att.attrelid = def.adrelid AND att.attnum = def.adnum
      JOIN pg_depend dep ON dep.classid = 'pg_attrdef'::regclass
                        AND dep.objid = def.oid
                        AND dep.refclassid = 'pg_class'::regclass
      JOIN pg_class seq ON seq.oid = dep.refobjid AND seq.relkind = 'S'
     WHERE def.adrelid = 'wv_logs'::regclass
       AND att.attname = 'log_id';

    IF log_id_sequence IS NOT NULL THEN
        EXECUTE format('ALTER SEQUENCE %s AS bigint', log_id_sequence);
    END IF;
EXCEPTION
    WHEN insufficient_privilege THEN
        RAISE WARNING 'wv_logs.log_id is bigint, but sequence % is still integer: its owner must run ALTER SEQUENCE % AS bigint', log_id_sequence, log_id_sequence;
END
$$;
