/*
=============================================================
Procedure: bronze.load_bronze
=============================================================
Tujuan:
    Memuat data dari file CSV (CRM dan ERP) ke tabel bronze.
    Setiap tabel dikosongkan dulu (TRUNCATE), lalu diisi ulang (COPY).
    Setiap langkah dicetak beserta durasinya, lalu total durasi seluruh proses.

Cara pakai:
    CALL bronze.load_bronze();
=============================================================
*/
CREATE OR REPLACE PROCEDURE bronze.load_bronze()
LANGUAGE plpgsql
AS $$
DECLARE
    v_batch_start  TIMESTAMP;   -- waktu mulai seluruh proses
    v_start        TIMESTAMP;   -- waktu mulai tiap langkah
    v_rows         BIGINT;      -- jumlah baris yang dimuat
BEGIN
    v_batch_start := clock_timestamp();
    RAISE NOTICE '================================================';
    RAISE NOTICE 'Mulai load Bronze Layer';
    RAISE NOTICE '================================================';

    -- ===================== CRM =====================
    RAISE NOTICE '------------------------------------------------';
    RAISE NOTICE 'Load tabel CRM';
    RAISE NOTICE '------------------------------------------------';

    -- crm_cust_info
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & load: bronze.crm_cust_info';
    TRUNCATE TABLE bronze.crm_cust_info;
    COPY bronze.crm_cust_info
    FROM '/var/lib/postgresql/datasets/source_crm/cust_info.csv'
    WITH (FORMAT csv, HEADER true);
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   % baris, durasi: % detik', v_rows,
        ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    -- crm_prd_info
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & load: bronze.crm_prd_info';
    TRUNCATE TABLE bronze.crm_prd_info;
    COPY bronze.crm_prd_info
    FROM '/var/lib/postgresql/datasets/source_crm/prd_info.csv'
    WITH (FORMAT csv, HEADER true);
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   % baris, durasi: % detik', v_rows,
        ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    -- crm_sales_details
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & load: bronze.crm_sales_details';
    TRUNCATE TABLE bronze.crm_sales_details;
    COPY bronze.crm_sales_details
    FROM '/var/lib/postgresql/datasets/source_crm/sales_details.csv'
    WITH (FORMAT csv, HEADER true);
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   % baris, durasi: % detik', v_rows,
        ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    -- ===================== ERP =====================
    RAISE NOTICE '------------------------------------------------';
    RAISE NOTICE 'Load tabel ERP';
    RAISE NOTICE '------------------------------------------------';

    -- erp_cust_az12
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & load: bronze.erp_cust_az12';
    TRUNCATE TABLE bronze.erp_cust_az12;
    COPY bronze.erp_cust_az12
    FROM '/var/lib/postgresql/datasets/source_erp/CUST_AZ12.csv'
    WITH (FORMAT csv, HEADER true);
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   % baris, durasi: % detik', v_rows,
        ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    -- erp_loc_a101
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & load: bronze.erp_loc_a101';
    TRUNCATE TABLE bronze.erp_loc_a101;
    COPY bronze.erp_loc_a101
    FROM '/var/lib/postgresql/datasets/source_erp/LOC_A101.csv'
    WITH (FORMAT csv, HEADER true);
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   % baris, durasi: % detik', v_rows,
        ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    -- erp_px_cat_g1v2
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & load: bronze.erp_px_cat_g1v2';
    TRUNCATE TABLE bronze.erp_px_cat_g1v2;
    COPY bronze.erp_px_cat_g1v2
    FROM '/var/lib/postgresql/datasets/source_erp/PX_CAT_G1V2.csv'
    WITH (FORMAT csv, HEADER true);
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   % baris, durasi: % detik', v_rows,
        ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    -- ===================== Selesai =====================
    RAISE NOTICE '================================================';
    RAISE NOTICE 'Load Bronze Layer selesai';
    RAISE NOTICE 'Total durasi: % detik',
        ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_batch_start)::numeric, 3);
    RAISE NOTICE '================================================';

EXCEPTION
    WHEN OTHERS THEN
        -- Kalau ada error, tampilkan pesannya lalu hentikan proses
        RAISE NOTICE '================================================';
        RAISE NOTICE 'ERROR saat load Bronze Layer';
        RAISE NOTICE 'Pesan : %', SQLERRM;
        RAISE NOTICE 'Kode  : %', SQLSTATE;
        RAISE NOTICE '================================================';
        RAISE;  -- lempar ulang error-nya supaya proses dibatalkan
END;
$$;
