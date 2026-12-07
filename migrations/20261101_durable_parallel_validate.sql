-- requires-feature: durable
-- Separate validation from the schema expansion transaction.
ALTER TABLE wv_durable_step VALIDATE CONSTRAINT wv_durable_step_kind_check;
ALTER TABLE wv_durable_wait VALIDATE CONSTRAINT wv_durable_wait_kind_check;
