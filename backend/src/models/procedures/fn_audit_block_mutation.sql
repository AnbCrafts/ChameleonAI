-- Function: fn_audit_block_mutation
-- Database: platform_control_db & shared_data_plane_db / db_t_<ulid>
-- Category: Audit & Reliability
-- Purpose: Trigger function (BEFORE UPDATE OR DELETE) raising an exception to enforce append-only audit log immutability.

CREATE OR REPLACE FUNCTION fn_audit_block_mutation()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    RAISE EXCEPTION 'Audit logs are append-only and immutable (operation: % on %).', TG_OP, TG_TABLE_NAME
        USING ERRCODE = '42501';
END;
$$;
