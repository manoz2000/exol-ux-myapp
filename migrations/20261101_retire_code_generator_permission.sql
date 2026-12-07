-- Migration: 20261101_retire_code_generator_permission.sql
--
-- The Code Generator page is gone, so nothing checks `core.codeGenerator.use` and no build defines it.
-- A grant of an undefined key is inert; this removes the rows so the roles data says what the code does.

DELETE FROM wv_role_permissions WHERE permission_key = 'core.codeGenerator.use';
