-- Database: platform_control_db
-- Itemized purchased chatbot licenses and infrastructure add-ons (Dedicated DB, extra storage).

CREATE TABLE IF NOT EXISTS subscription_items (
    id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    subscription_id  UUID NOT NULL REFERENCES subscriptions(id) ON DELETE CASCADE,
    tenant_id        UUID NOT NULL REFERENCES tenants(id) ON DELETE CASCADE,
    bot_id           UUID REFERENCES chatbots(id) ON DELETE SET NULL,
    item_type        TEXT NOT NULL
                     CHECK (item_type IN ('bot_license', 'dedicated_db_addon', 'extra_storage')),
    unit_price_cents BIGINT NOT NULL CHECK (unit_price_cents >= 0),
    quantity         INTEGER NOT NULL DEFAULT 1 CHECK (quantity > 0),
    auto_renew       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_subscription_items_sub ON subscription_items (subscription_id);
CREATE INDEX IF NOT EXISTS idx_subscription_items_tenant ON subscription_items (tenant_id);
