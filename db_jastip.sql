-- =============================================================
-- DATABASE: Jasa Titip (Jastip) Application
-- PostgreSQL Schema
-- =============================================================

-- Create database (run separately if needed)
-- CREATE DATABASE db_jastip;

-- Enable UUID extension
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- =============================================================
-- ENUMS
-- =============================================================

CREATE TYPE user_role AS ENUM ('superadmin', 'admin', 'jastip_provider', 'customer');
CREATE TYPE order_status AS ENUM (
    'pending',           -- Menunggu konfirmasi
    'confirmed',         -- Dikonfirmasi oleh provider
    'payment_pending',   -- Menunggu pembayaran DP/full
    'purchased',         -- Barang sudah dibeli provider
    'shipped',           -- Dalam pengiriman
    'delivered',         -- Barang sampai
    'completed',         -- Selesai
    'cancelled',         -- Dibatalkan
    'refunded'           -- Dikembalikan/dana refund
);
CREATE TYPE payment_status AS ENUM ('pending', 'partial', 'paid', 'failed', 'refunded');
CREATE TYPE payment_method AS ENUM ('transfer_bank', 'e_wallet', 'cash', 'cod');
CREATE TYPE shipment_status AS ENUM ('pending', 'packing', 'shipped', 'delivered', 'returned');
CREATE TYPE notification_type AS ENUM ('order_update', 'payment_update', 'shipment_update', 'promo', 'system');
CREATE TYPE review_type AS ENUM ('product', 'provider');

-- =============================================================
-- TABLE: roles
-- =============================================================

CREATE TABLE roles (
    id          SERIAL PRIMARY KEY,
    name        VARCHAR(50) NOT NULL UNIQUE,
    description TEXT,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: users
-- =============================================================

CREATE TABLE users (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    email           VARCHAR(255) NOT NULL UNIQUE,
    phone           VARCHAR(20),
    password_hash   VARCHAR(255) NOT NULL,
    full_name       VARCHAR(150) NOT NULL,
    avatar_url      TEXT,
    role_id         INT NOT NULL DEFAULT 4 REFERENCES roles(id),
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    email_verified_at TIMESTAMPTZ,
    phone_verified_at  TIMESTAMPTZ,
    last_login_at   TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: user_addresses
-- =============================================================

CREATE TABLE user_addresses (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    label           VARCHAR(50) NOT NULL DEFAULT 'Rumah',
    recipient_name  VARCHAR(150) NOT NULL,
    recipient_phone VARCHAR(20) NOT NULL,
    province        VARCHAR(100) NOT NULL,
    city            VARCHAR(100) NOT NULL,
    district        VARCHAR(100),
    subdistrict     VARCHAR(100),
    postal_code     VARCHAR(10),
    full_address    TEXT NOT NULL,
    is_default      BOOLEAN NOT NULL DEFAULT FALSE,
    latitude        DECIMAL(10, 7),
    longitude       DECIMAL(10, 7),
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: stores (toko tempat jastip provider belanja)
-- =============================================================

CREATE TABLE stores (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name            VARCHAR(200) NOT NULL,
    description     TEXT,
    logo_url        TEXT,
    city            VARCHAR(100),
    address         TEXT,
    phone           VARCHAR(20),
    website         VARCHAR(255),
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: categories
-- =============================================================

CREATE TABLE categories (
    id              SERIAL PRIMARY KEY,
    name            VARCHAR(100) NOT NULL,
    slug            VARCHAR(120) NOT NULL UNIQUE,
    description     TEXT,
    parent_id       INT REFERENCES categories(id) ON DELETE SET NULL,
    icon_url        TEXT,
    sort_order      INT NOT NULL DEFAULT 0,
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: products
-- =============================================================

CREATE TABLE products (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    store_id        UUID NOT NULL REFERENCES stores(id) ON DELETE CASCADE,
    category_id     INT REFERENCES categories(id) ON DELETE SET NULL,
    name            VARCHAR(250) NOT NULL,
    slug            VARCHAR(280) NOT NULL UNIQUE,
    description     TEXT,
    price           DECIMAL(15, 2) NOT NULL,
    original_price  DECIMAL(15, 2),
    currency        VARCHAR(10) NOT NULL DEFAULT 'IDR',
    stock           INT NOT NULL DEFAULT 0,
    weight_gram     INT,
    image_url       TEXT,
    image_urls      TEXT[],
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    is_featured     BOOLEAN NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: jastip_rates (tarif jasa titip per provider)
-- =============================================================

CREATE TABLE jastip_rates (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    provider_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    origin_city     VARCHAR(100) NOT NULL,
    destination_city VARCHAR(100) NOT NULL,
    service_fee_percent DECIMAL(5, 2) NOT NULL DEFAULT 10.00,
    service_fee_fixed   DECIMAL(15, 2) NOT NULL DEFAULT 0,
    shipping_fee    DECIMAL(15, 2) NOT NULL DEFAULT 0,
    min_weight_free_shipping INT NOT NULL DEFAULT 0,
    estimated_days  INT,
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(provider_id, origin_city, destination_city)
);

-- =============================================================
-- TABLE: orders (transaksi utama jastip)
-- =============================================================

CREATE TABLE orders (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_number    VARCHAR(30) NOT NULL UNIQUE,
    customer_id     UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    provider_id     UUID NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
    status          order_status NOT NULL DEFAULT 'pending',
    notes           TEXT,
    -- Harga
    subtotal        DECIMAL(15, 2) NOT NULL DEFAULT 0,
    service_fee     DECIMAL(15, 2) NOT NULL DEFAULT 0,
    shipping_fee    DECIMAL(15, 2) NOT NULL DEFAULT 0,
    insurance_fee   DECIMAL(15, 2) NOT NULL DEFAULT 0,
    tax             DECIMAL(15, 2) NOT NULL DEFAULT 0,
    discount        DECIMAL(15, 2) NOT NULL DEFAULT 0,
    total_amount    DECIMAL(15, 2) NOT NULL DEFAULT 0,
    -- Delivery
    shipping_address_id UUID REFERENCES user_addresses(id) ON DELETE SET NULL,
    shipment_status shipment_status,
    tracking_number VARCHAR(100),
    courier         VARCHAR(100),
    -- Timeline
    confirmed_at    TIMESTAMPTZ,
    purchased_at    TIMESTAMPTZ,
    shipped_at      TIMESTAMPTZ,
    delivered_at    TIMESTAMPTZ,
    completed_at    TIMESTAMPTZ,
    cancelled_at    TIMESTAMPTZ,
    cancel_reason   TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: order_items
-- =============================================================

CREATE TABLE order_items (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id        UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    product_id      UUID NOT NULL REFERENCES products(id) ON DELETE RESTRICT,
    product_name    VARCHAR(250) NOT NULL,
    product_image   TEXT,
    quantity        INT NOT NULL CHECK (quantity > 0),
    unit_price      DECIMAL(15, 2) NOT NULL,
    subtotal        DECIMAL(15, 2) NOT NULL,
    notes           TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: order_status_history (audit trail)
-- =============================================================

CREATE TABLE order_status_history (
    id              BIGSERIAL PRIMARY KEY,
    order_id        UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    from_status     order_status,
    to_status       order_status NOT NULL,
    changed_by      UUID REFERENCES users(id) ON DELETE SET NULL,
    notes           TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: payments
-- =============================================================

CREATE TABLE payments (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id        UUID NOT NULL REFERENCES orders(id) ON DELETE RESTRICT,
    payment_method  payment_method NOT NULL,
    payment_status  payment_status NOT NULL DEFAULT 'pending',
    amount          DECIMAL(15, 2) NOT NULL,
    -- DP / cicilan
    payment_type    VARCHAR(20) NOT NULL DEFAULT 'full'
                    CHECK (payment_type IN ('dp', 'full', 'remaining')),
    -- Bukti bayar
    proof_image_url TEXT,
    -- Referensi
    bank_name       VARCHAR(100),
    bank_account_name VARCHAR(150),
    bank_account_number VARCHAR(50),
    e_wallet_name   VARCHAR(50),
    transaction_ref VARCHAR(255),
    -- Timeline
    paid_at         TIMESTAMPTZ,
    confirmed_at    TIMESTAMPTZ,
    expired_at      TIMESTAMPTZ,
    notes           TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: shipments (pengiriman)
-- =============================================================

CREATE TABLE shipments (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id        UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    courier         VARCHAR(100) NOT NULL,
    courier_service VARCHAR(100),
    tracking_number VARCHAR(100),
    -- Origin
    origin_city     VARCHAR(100) NOT NULL,
    origin_address  TEXT,
    -- Destination
    destination_id  UUID REFERENCES user_addresses(id) ON DELETE SET NULL,
    destination_city VARCHAR(100) NOT NULL,
    destination_address TEXT NOT NULL,
    recipient_name  VARCHAR(150) NOT NULL,
    recipient_phone VARCHAR(20) NOT NULL,
    -- Details
    weight_gram     INT NOT NULL DEFAULT 0,
    shipping_cost   DECIMAL(15, 2) NOT NULL DEFAULT 0,
    status          shipment_status NOT NULL DEFAULT 'pending',
    estimated_delivery DATE,
    -- Timeline
    picked_at       TIMESTAMPTZ,
    delivered_at    TIMESTAMPTZ,
    notes           TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: reviews
-- =============================================================

CREATE TABLE reviews (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id        UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    reviewer_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    reviewee_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    type            review_type NOT NULL,
    rating          INT NOT NULL CHECK (rating >= 1 AND rating <= 5),
    title           VARCHAR(200),
    comment         TEXT,
    is_anonymous    BOOLEAN NOT NULL DEFAULT FALSE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(order_id, reviewer_id, type)
);

-- =============================================================
-- TABLE: notifications
-- =============================================================

CREATE TABLE notifications (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id         UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    type            notification_type NOT NULL,
    title           VARCHAR(200) NOT NULL,
    body            TEXT,
    reference_type  VARCHAR(50),
    reference_id    UUID,
    is_read         BOOLEAN NOT NULL DEFAULT FALSE,
    read_at         TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: wishlist (wishlist customer ke provider)
-- =============================================================

CREATE TABLE wishlist (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    product_id      UUID NOT NULL REFERENCES products(id) ON DELETE CASCADE,
    quantity        INT NOT NULL DEFAULT 1,
    notes           TEXT,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE(customer_id, product_id)
);

-- =============================================================
-- TABLE: conversations (chat antara customer & provider)
-- =============================================================

CREATE TABLE conversations (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id        UUID REFERENCES orders(id) ON DELETE CASCADE,
    customer_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    provider_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    last_message_at TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- TABLE: messages
-- =============================================================

CREATE TABLE messages (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    conversation_id UUID NOT NULL REFERENCES conversations(id) ON DELETE CASCADE,
    sender_id       UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    message         TEXT NOT NULL,
    attachment_url  TEXT,
    is_read         BOOLEAN NOT NULL DEFAULT FALSE,
    read_at         TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =============================================================
-- INDEXES
-- =============================================================

-- Users
CREATE INDEX idx_users_email ON users(email);
CREATE INDEX idx_users_role_id ON users(role_id);
CREATE INDEX idx_users_phone ON users(phone) WHERE phone IS NOT NULL;

-- User Addresses
CREATE INDEX idx_user_addresses_user_id ON user_addresses(user_id);

-- Products
CREATE INDEX idx_products_store_id ON products(store_id);
CREATE INDEX idx_products_category_id ON products(category_id);
CREATE INDEX idx_products_slug ON products(slug);
CREATE INDEX idx_products_is_active ON products(is_active);
CREATE INDEX idx_products_is_featured ON products(is_featured) WHERE is_featured = TRUE;
CREATE INDEX idx_products_name_search ON products USING gin(to_tsvector('simple', name));

-- Orders
CREATE INDEX idx_orders_customer_id ON orders(customer_id);
CREATE INDEX idx_orders_provider_id ON orders(provider_id);
CREATE INDEX idx_orders_status ON orders(status);
CREATE INDEX idx_orders_order_number ON orders(order_number);
CREATE INDEX idx_orders_created_at ON orders(created_at DESC);

-- Order Items
CREATE INDEX idx_order_items_order_id ON order_items(order_id);
CREATE INDEX idx_order_items_product_id ON order_items(product_id);

-- Order Status History
CREATE INDEX idx_order_status_history_order_id ON order_status_history(order_id);

-- Payments
CREATE INDEX idx_payments_order_id ON payments(order_id);
CREATE INDEX idx_payments_payment_status ON payments(payment_status);

-- Shipments
CREATE INDEX idx_shipments_order_id ON shipments(order_id);
CREATE INDEX idx_shipments_tracking_number ON shipments(tracking_number) WHERE tracking_number IS NOT NULL;

-- Reviews
CREATE INDEX idx_reviews_order_id ON reviews(order_id);
CREATE INDEX idx_reviews_reviewee_id ON reviews(reviewee_id);
CREATE INDEX idx_reviews_rating ON reviews(rating);

-- Notifications
CREATE INDEX idx_notifications_user_id ON notifications(user_id);
CREATE INDEX idx_notifications_is_read ON notifications(user_id, is_read) WHERE is_read = FALSE;

-- Conversations & Messages
CREATE INDEX idx_conversations_order_id ON conversations(order_id);
CREATE INDEX idx_messages_conversation_id ON messages(conversation_id);

-- =============================================================
-- FUNCTIONS & TRIGGERS
-- =============================================================

-- Auto-update updated_at
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_users_updated_at
    BEFORE UPDATE ON users
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_user_addresses_updated_at
    BEFORE UPDATE ON user_addresses
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_stores_updated_at
    BEFORE UPDATE ON stores
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_categories_updated_at
    BEFORE UPDATE ON categories
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_products_updated_at
    BEFORE UPDATE ON products
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_jastip_rates_updated_at
    BEFORE UPDATE ON jastip_rates
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_orders_updated_at
    BEFORE UPDATE ON orders
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_payments_updated_at
    BEFORE UPDATE ON payments
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_shipments_updated_at
    BEFORE UPDATE ON shipments
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

CREATE TRIGGER trg_reviews_updated_at
    BEFORE UPDATE ON reviews
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- Auto-generate order number
CREATE OR REPLACE FUNCTION generate_order_number()
RETURNS TRIGGER AS $$
DECLARE
    date_part VARCHAR(8);
    seq_part VARCHAR(6);
BEGIN
    date_part := TO_CHAR(NOW(), 'YYYYMMDD');
    seq_part := LPAD(FLOOR(RANDOM() * 999999)::INT::TEXT, 6, '0');
    NEW.order_number := 'JSP-' || date_part || '-' || seq_part;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_orders_order_number
    BEFORE INSERT ON orders
    FOR EACH ROW
    WHEN (NEW.order_number IS NULL)
    EXECUTE FUNCTION generate_order_number();

-- Log order status changes
CREATE OR REPLACE FUNCTION log_order_status_change()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status IS DISTINCT FROM NEW.status THEN
        INSERT INTO order_status_history (order_id, from_status, to_status, changed_by, notes)
        VALUES (
            NEW.id,
            OLD.status,
            NEW.status,
            NULL,
            'Status berubah dari ' || OLD.status::TEXT || ' ke ' || NEW.status::TEXT
        );
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_orders_status_change
    AFTER UPDATE OF status ON orders
    FOR EACH ROW
    EXECUTE FUNCTION log_order_status_change();

-- =============================================================
-- SEED DATA
-- =============================================================

-- Roles
INSERT INTO roles (id, name, description) VALUES
    (1, 'superadmin', 'Super Administrator - akses penuh sistem'),
    (2, 'admin', 'Administrator - manajemen konten dan user'),
    (3, 'jastip_provider', 'Penyedia jasa titip'),
    (4, 'customer', 'Pengguna / pelanggan jasa titip');

-- Reset sequence
SELECT SETVAL('roles_id_seq', (SELECT MAX(id) FROM roles));

-- Categories
INSERT INTO categories (id, name, slug, description, sort_order) VALUES
    (1, 'Fashion & Busana', 'fashion-busana', 'Pakaian, sepatu, aksesoris fashion', 1),
    (2, 'Makanan & Minuman', 'makanan-minuman', 'Camilan, makanan khas, minuman', 2),
    (3, 'Kecantikan & Skincare', 'kecantikan-skincare', 'Produk kecantikan dan perawatan kulit', 3),
    (4, 'Elektronik', 'elektronik', 'Gadget, aksesoris elektronik', 4),
    (5, 'Kesehatan', 'kesehatan', 'Vitamin, obat-obatan, suplemen', 5),
    (6, 'Perlengkapan Rumah', 'perlengkapan-rumah', 'Peralatan rumah tangga, dekorasi', 6),
    (7, 'Olahraga & Outdoor', 'olahraga-outdoor', 'Alat olahraga, perlengkapan outdoor', 7),
    (8, 'Buku & Alat Tulis', 'buku-alat-tulis', 'Buku, stationery, perlengkapan kantor', 8),
    (9, 'Mainan & Hobi', 'mainan-hobi', 'Mainan, koleksi, hobi', 9),
    (10, 'Lainnya', 'lainnya', 'Kategori lainnya', 99);

SELECT SETVAL('categories_id_seq', (SELECT MAX(id) FROM categories));

-- =============================================================
-- SAMPLE DATA (opsional — hapus jika tidak dibutuhkan)
-- =============================================================

-- Sample stores
INSERT INTO stores (id, name, city, is_active) VALUES
    ('a0000001-0000-0000-0000-000000000001', 'Uniqlo', 'Jakarta', TRUE),
    ('a0000001-0000-0000-0000-000000000002', 'Muji', 'Jakarta', TRUE),
    ('a0000001-0000-0000-0000-000000000003', 'Sephora', 'Jakarta', TRUE),
    ('a0000001-0000-0000-0000-000000000004', 'Ace Hardware', 'Jakarta', TRUE),
    ('a0000001-0000-0000-0000-000000000005', 'Don Don Donki', 'Jakarta', TRUE);

-- Sample admin user (password: admin123 — ganti di production!)
INSERT INTO users (id, email, password_hash, full_name, role_id) VALUES
    ('b0000001-0000-0000-0000-000000000001',
     'admin@jastip.app',
     '$2b$12$LJ3m4ys3Lk0TSwHnbfOM5O1gKmR1O7.n4O.fFZXZwG.wM5ZyF2zS',
     'Admin Jastip',
     1);

SELECT SETVAL('users_id_seq', (SELECT MAX(id) FROM users));

-- =============================================================
-- DATABASE-LEVEL CONFIGURATION
-- =============================================================

-- Disable DELIMITER changes — gunakan statement separator default
-- (sudah pakai semicolon yang compatible dengan psql dan pgAdmin)

-- =============================================================
-- END OF SCHEMA
-- =============================================================
