-- Migration: 20261009_remove_root.sql
--
-- Removes the `root` role (spec: docs/superpowers/specs/2026-10-09-core-roles-grants-in-migrations-design.md
-- §4.8, §9 step 2). Without `grants_all`, `root` and `admin` would differ only by their grants, and
-- every 1.x role list that names `root` also names `admin`, so moving `root`'s holders to `admin`
-- changes no one's access.
--
-- Runs after 20261009_permissions_grants.sql (filename order), so `admin` already holds core's
-- grants and the grants written there to `root` are deleted here with the role.
--
-- Unconditional. Tables that exist only behind a feature gate (Command Center's `cc_*`, SCIM's
-- mapping table) are probed with to_regclass inside anonymous DO blocks and written through EXECUTE,
-- so this file runs whether or not those features were ever enabled; a gated migration that creates
-- one of them later creates it empty. The always-on tables are guarded the same way. No function is
-- created. Runs inside the migration runner's single transaction; re-running it is a no-op.

-- ---------------------------------------------------------------------------
-- 1. Assignments. Every `root` assignment gets an `admin` assignment with the same dates. Where the
-- user already holds `admin`, the one row (the key is user_name, role_code) keeps the wider range:
-- the earlier start and the later end (open-ended wins).
-- ---------------------------------------------------------------------------
INSERT INTO wv_user_roles (role_code, user_name, created_at, created_by, updated_at, updated_by, start_date,
                           end_date, app_id)
SELECT 'admin', ur.user_name, now(), 'migration', now(), 'migration', ur.start_date, ur.end_date, ur.app_id
  FROM wv_user_roles ur
 WHERE ur.role_code = 'root'
ON CONFLICT (user_name, role_code) DO UPDATE
   SET start_date = LEAST(wv_user_roles.start_date, EXCLUDED.start_date),
       end_date   = CASE
                        WHEN wv_user_roles.end_date IS NULL OR EXCLUDED.end_date IS NULL THEN NULL
                        ELSE GREATEST(wv_user_roles.end_date, EXCLUDED.end_date)
                    END,
       updated_at = now(),
       updated_by = 'migration'
 WHERE EXCLUDED.start_date < wv_user_roles.start_date
    OR (wv_user_roles.end_date IS NOT NULL
        AND (EXCLUDED.end_date IS NULL OR EXCLUDED.end_date > wv_user_roles.end_date));

-- ---------------------------------------------------------------------------
-- 2. Stored audiences (role lists kept as data). A list naming `root` names `admin` instead: `root`
-- is dropped and `admin` added unless the list already has it, so no deleted code is left behind for
-- a later role of the same name to inherit.
-- ---------------------------------------------------------------------------

-- text[] audiences: Command Center domains, skills, knowledge bases, external MCP servers and
-- dashboards (commandCenter), and release-flag targeting.
DO $$
DECLARE
    target record;
BEGIN
    FOR target IN
        SELECT t.table_name, t.column_name
          FROM (VALUES ('cc_domains', 'allowed_roles'),
                       ('cc_skills', 'required_roles'),
                       ('cc_knowledge_bases', 'required_roles'),
                       ('cc_mcp_servers', 'allowed_roles'),
                       ('cc_dashboards', 'shared_with_roles'),
                       ('wv_feature_flags', 'roles')) AS t(table_name, column_name)
    LOOP
        CONTINUE WHEN to_regclass(target.table_name) IS NULL;
        EXECUTE format(
            'UPDATE %1$I SET %2$I = array_remove(%2$I, ''root'') || CASE WHEN ''admin'' = ANY (%2$I) THEN ''{}''::text[] ELSE ARRAY[''admin''] END WHERE ''root'' = ANY (%2$I)',
            target.table_name, target.column_name);
    END LOOP;
END $$;

-- Role-scoped Command Center memories name one role (scope_ref_id): `root`'s become `admin`'s.
DO $$
BEGIN
    IF to_regclass('cc_memories') IS NOT NULL THEN
        EXECUTE 'UPDATE cc_memories SET scope_ref_id = ''admin'' WHERE scope = ''role'' AND scope_ref_id = ''root''';
    END IF;
END $$;

-- Pending and past workflow approval requests (jsonb array of role codes).
DO $$
BEGIN
    IF to_regclass('wv_workflow_approval_requests') IS NOT NULL THEN
        UPDATE wv_workflow_approval_requests
           SET approver_roles = (approver_roles - 'root')
                                || CASE WHEN approver_roles ? 'admin' THEN '[]'::jsonb ELSE '["admin"]'::jsonb END
         WHERE jsonb_typeof(approver_roles) = 'array'
           AND approver_roles ? 'root';
    END IF;
END $$;

-- Workflow approval steps: `nodes[i].data.config.approverRoles`, read by the approval step as a JSON
-- array string or a comma-separated string (src/plugins/wayvo/steps/approval.ts), or stored as a
-- jsonb array. Each keeps its form. A value holding a template (`{{…}}`) is resolved at run time and
-- is left alone.
DO $$
DECLARE
    v_workflow record;
    v_nodes    jsonb;
    v_raw      jsonb;
    v_text     text;
    v_list     text[];
    v_is_json  boolean;
    v_changed  boolean;
    v_path     text[];
    i          integer;
BEGIN
    IF to_regclass('wv_workflows') IS NULL THEN
        RETURN;
    END IF;
    FOR v_workflow IN
        SELECT w.id, w.nodes
          FROM wv_workflows w
         WHERE jsonb_typeof(w.nodes) = 'array'
           AND strpos(w.nodes::text, 'approverRoles') > 0
    LOOP
        v_nodes := v_workflow.nodes;
        v_changed := false;
        FOR i IN 0 .. jsonb_array_length(v_nodes) - 1 LOOP
            v_path := ARRAY[i::text, 'data', 'config', 'approverRoles'];
            v_raw := v_nodes #> v_path;
            CONTINUE WHEN v_raw IS NULL OR jsonb_typeof(v_raw) NOT IN ('array', 'string');
            v_is_json := jsonb_typeof(v_raw) = 'array';
            v_text := NULL;
            v_list := NULL;
            IF v_is_json THEN
                v_list := ARRAY(SELECT btrim(e) FROM jsonb_array_elements_text(v_raw) AS t(e) WHERE btrim(e) <> '');
            ELSE
                v_text := btrim(v_raw #>> '{}');
                CONTINUE WHEN strpos(v_text, '{{') > 0;
                IF left(v_text, 1) = '[' THEN
                    BEGIN
                        IF jsonb_typeof(v_text::jsonb) = 'array' THEN
                            v_list := ARRAY(SELECT btrim(e) FROM jsonb_array_elements_text(v_text::jsonb) AS t(e)
                                             WHERE btrim(e) <> '');
                            v_is_json := true;
                        END IF;
                    EXCEPTION WHEN invalid_text_representation THEN
                        v_is_json := false;
                    END;
                END IF;
                IF NOT v_is_json THEN
                    v_list := ARRAY(SELECT btrim(e) FROM unnest(string_to_array(v_text, ',')) AS t(e)
                                     WHERE btrim(e) <> '');
                END IF;
            END IF;
            CONTINUE WHEN NOT COALESCE('root' = ANY (v_list), false);
            v_list := array_remove(v_list, 'root');
            IF NOT ('admin' = ANY (v_list)) THEN
                v_list := v_list || 'admin'::text;
            END IF;
            IF jsonb_typeof(v_raw) = 'array' THEN
                v_nodes := jsonb_set(v_nodes, v_path, to_jsonb(v_list));
            ELSIF v_is_json THEN
                v_nodes := jsonb_set(v_nodes, v_path, to_jsonb(to_jsonb(v_list)::text));
            ELSE
                v_nodes := jsonb_set(v_nodes, v_path, to_jsonb(array_to_string(v_list, ', ')));
            END IF;
            v_changed := true;
        END LOOP;
        IF v_changed THEN
            UPDATE wv_workflows SET nodes = v_nodes WHERE id = v_workflow.id;
        END IF;
    END LOOP;
END $$;

-- Profile option values at the `root` role level move to `admin`, unless `admin` already has a value
-- for that option in that app; then the `root` value is dropped.
DO $$
BEGIN
    IF to_regclass('wv_profile_option_values') IS NULL THEN
        RETURN;
    END IF;
    UPDATE wv_profile_option_values v
       SET level_value = 'admin',
           updated_at = now(),
           updated_by = 'migration'
     WHERE v.level = 'role'
       AND v.level_value = 'root'
       AND NOT EXISTS (
            SELECT 1
              FROM wv_profile_option_values a
             WHERE a.app_id = v.app_id
               AND a.option_key = v.option_key
               AND a.level = 'role'
               AND a.level_value = 'admin'
       );
    DELETE FROM wv_profile_option_values WHERE level = 'role' AND level_value = 'root';
END $$;

-- ---------------------------------------------------------------------------
-- 3. SCIM mappings to `root` (matched case-insensitively, as SCIM's role filter is). Not moved:
-- `admin` is privileged and may not be mapped to a SCIM group.
-- ---------------------------------------------------------------------------
DO $$
BEGIN
    IF to_regclass('wv_scim_group_roles') IS NOT NULL THEN
        EXECUTE 'DELETE FROM wv_scim_group_roles WHERE lower(role_code) = ''root''';
    END IF;
END $$;

-- ---------------------------------------------------------------------------
-- 4. The role: its grants, its assignments, then the row.
-- ---------------------------------------------------------------------------
DELETE FROM wv_role_permissions WHERE role_code = 'root';
DELETE FROM wv_user_roles WHERE role_code = 'root';
DELETE FROM wv_roles WHERE role_code = 'root';
