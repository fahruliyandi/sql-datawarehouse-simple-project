/*
=============================================================
DDL: Membuat tabel Bronze Layer
=============================================================
Tujuan:
    Membuat 6 tabel di schema 'bronze' (3 dari CRM, 3 dari ERP).
    Kalau tabel sudah ada, tabel dihapus dulu lalu dibuat ulang.
    Nama tabel: <sistem sumber>_<nama file sumber>.
    Jalankan di database 'datawarehouse'.
=============================================================
*/

-- ===================== CRM =====================

-- Data pelanggan (cust_info.csv)
DROP TABLE IF EXISTS bronze.crm_cust_info;
CREATE TABLE bronze.crm_cust_info (
    cst_id              INT,
    cst_key             VARCHAR(50),
    cst_firstname       VARCHAR(50),
    cst_lastname        VARCHAR(50),
    cst_marital_status  VARCHAR(50),
    cst_gndr            VARCHAR(50),
    cst_create_date     DATE
);

-- Data produk (prd_info.csv)
DROP TABLE IF EXISTS bronze.crm_prd_info;
CREATE TABLE bronze.crm_prd_info (
    prd_id        INT,
    prd_key       VARCHAR(50),
    prd_nm        VARCHAR(100),
    prd_cost      INT,
    prd_line      VARCHAR(50),
    prd_start_dt  DATE,
    prd_end_dt    DATE
);

-- Data order penjualan (sales_details.csv)
DROP TABLE IF EXISTS bronze.crm_sales_details;
CREATE TABLE bronze.crm_sales_details (
    sls_ord_num   VARCHAR(50),
    sls_prd_key   VARCHAR(50),
    sls_cust_id   INT,
    sls_order_dt  INT,  
    sls_ship_dt   INT,
    sls_due_dt    INT,
    sls_sales     INT,
    sls_quantity  INT,
    sls_price     INT
);

-- ===================== ERP =====================

-- Tanggal lahir dan gender pelanggan (CUST_AZ12.csv)
DROP TABLE IF EXISTS bronze.erp_cust_az12;
CREATE TABLE bronze.erp_cust_az12 (
    cid    VARCHAR(50),
    bdate  DATE,
    gen    VARCHAR(50)
);

-- Lokasi atau negara pelanggan (LOC_A101.csv)
DROP TABLE IF EXISTS bronze.erp_loc_a101;
CREATE TABLE bronze.erp_loc_a101 (
    cid    VARCHAR(50),
    cntry  VARCHAR(50)
);

-- Kategori produk (PX_CAT_G1V2.csv)
DROP TABLE IF EXISTS bronze.erp_px_cat_g1v2;
CREATE TABLE bronze.erp_px_cat_g1v2 (
    id           VARCHAR(50),
    cat          VARCHAR(50),
    subcat       VARCHAR(50),
    maintenance  VARCHAR(50)
);
