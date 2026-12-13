/*
===============================================================================
 Stored Procedure : silver.load_silver()
 Tujuan           : ETL Bronze -> Silver.
                    1. TRUNCATE tiap tabel silver
                    2. INSERT data bronze yang sudah dibersihkan
                       (trim, standarisasi kode, dedup, perbaiki tanggal/angka)
                    Print step, jumlah row, dan durasi per tabel + total.
 Parameter        : tidak ada
 Cara pakai       : CALL silver.load_silver();
 Catatan DBeaver  : jalankan seluruh blok CREATE sebagai satu statement
                    (blok semua lalu Ctrl+Enter, atau Alt+X).
                    Output NOTICE ada di tab Output (Ctrl+Shift+O).
===============================================================================
*/
CREATE OR REPLACE PROCEDURE silver.load_silver()
LANGUAGE plpgsql
AS $$
DECLARE
    v_batch_start TIMESTAMP;
    v_start       TIMESTAMP;
    v_rows        BIGINT;
BEGIN
    v_batch_start := clock_timestamp();

    RAISE NOTICE '================================================';
    RAISE NOTICE 'Loading Silver Layer';
    RAISE NOTICE '================================================';

    RAISE NOTICE '------------------------------------------------';
    RAISE NOTICE 'Loading CRM Tables';
    RAISE NOTICE '------------------------------------------------';

    -- ---------------------------------------------------------------
    -- silver.crm_cust_info
    -- ---------------------------------------------------------------
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & insert: silver.crm_cust_info';
    TRUNCATE TABLE silver.crm_cust_info;
    INSERT INTO silver.crm_cust_info (cst_id, cst_key, cst_firstname, cst_lastname, cst_marital_status, cst_gndr, cst_create_date)
    SELECT
        cst_id,
        cst_key,
        TRIM(cst_firstname) AS cst_firstname,
        TRIM(cst_lastname)  AS cst_lastname,
        CASE WHEN TRIM(UPPER(cst_marital_status)) = 'S' THEN 'Single'
             WHEN TRIM(UPPER(cst_marital_status)) = 'M' THEN 'Married'
             ELSE 'n/a'
        END AS cst_marital_status,
        CASE WHEN TRIM(UPPER(cst_gndr)) = 'M' THEN 'Male'
             WHEN TRIM(UPPER(cst_gndr)) = 'F' THEN 'Female'
             ELSE 'n/a'
        END AS cst_gndr,
        cst_create_date
    FROM (
        SELECT *,
               ROW_NUMBER() OVER (PARTITION BY cst_id ORDER BY cst_create_date DESC) AS flag_last
        FROM bronze.crm_cust_info
        WHERE cst_id IS NOT NULL
    ) a
    WHERE a.flag_last = 1;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   Rows inserted : %', v_rows;
    RAISE NOTICE '   Duration      : % detik', ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    -- ---------------------------------------------------------------
    -- silver.crm_prd_info
    -- ---------------------------------------------------------------
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & insert: silver.crm_prd_info';
    TRUNCATE TABLE silver.crm_prd_info;
    INSERT INTO silver.crm_prd_info (prd_id, prd_cat_id, prd_key, prd_nm, prd_cost, prd_line, prd_start_dt, prd_end_dt)
    SELECT
        prd_id,
        REPLACE(TRIM(SUBSTRING(prd_key, 1, 5)), '-', '_') AS prd_cat_id,
        TRIM(SUBSTRING(prd_key, 7))                     AS prd_key,
        TRIM(prd_nm)                                    AS prd_nm,
        COALESCE(prd_cost, 0)                           AS prd_cost,
        CASE WHEN TRIM(UPPER(prd_line)) = 'M' THEN 'Mountain'
             WHEN TRIM(UPPER(prd_line)) = 'R' THEN 'Road'
             WHEN TRIM(UPPER(prd_line)) = 'S' THEN 'Other Sales'
             WHEN TRIM(UPPER(prd_line)) = 'T' THEN 'Touring'
             ELSE 'n/a'
        END AS prd_line,
        prd_start_dt::DATE AS prd_start_dt,
        -- ::DATE dulu baru -1 (TIMESTAMP - 1 error di PostgreSQL)
        (LEAD(prd_start_dt) OVER (PARTITION BY prd_key ORDER BY prd_start_dt))::DATE - 1 AS prd_end_dt
    FROM bronze.crm_prd_info;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   Rows inserted : %', v_rows;
    RAISE NOTICE '   Duration      : % detik', ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    -- ---------------------------------------------------------------
    -- silver.crm_sales_details
    -- ---------------------------------------------------------------
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & insert: silver.crm_sales_details';
    TRUNCATE TABLE silver.crm_sales_details;
    INSERT INTO silver.crm_sales_details (
        sls_ord_num, sls_prd_key, sls_cust_id,
        sls_order_dt, sls_ship_dt, sls_due_dt,
        sls_sales, sls_quantity, sls_price,
        dwh_is_sales_invalid
    )
    SELECT
        sls_ord_num,
        sls_prd_key,
        sls_cust_id,
        CASE WHEN sls_order_dt <= 0 OR LENGTH(sls_order_dt::TEXT) <> 8
               OR sls_order_dt NOT BETWEEN 19000101 AND 20500101 THEN NULL
             ELSE TO_DATE(sls_order_dt::TEXT, 'YYYYMMDD')
        END AS sls_order_dt,
        CASE WHEN sls_ship_dt <= 0 OR LENGTH(sls_ship_dt::TEXT) <> 8
               OR sls_ship_dt NOT BETWEEN 19000101 AND 20500101 THEN NULL
             ELSE TO_DATE(sls_ship_dt::TEXT, 'YYYYMMDD')
        END AS sls_ship_dt,
        CASE WHEN sls_due_dt <= 0 OR LENGTH(sls_due_dt::TEXT) <> 8
               OR sls_due_dt NOT BETWEEN 19000101 AND 20500101 THEN NULL
             ELSE TO_DATE(sls_due_dt::TEXT, 'YYYYMMDD')
        END AS sls_due_dt,
        CASE WHEN sls_sales IS NULL OR sls_sales <= 0 OR sls_sales <> sls_quantity * sls_price
             THEN sls_quantity * ABS(sls_price)
             ELSE sls_sales
        END AS sls_sales,
        CASE WHEN sls_quantity IS NULL OR sls_quantity <= 0
             THEN sls_sales / NULLIF(ABS(sls_price), 0)
             ELSE sls_quantity
        END AS sls_quantity,
        CASE WHEN sls_price IS NULL OR sls_price <= 0
             THEN ABS(sls_sales) / NULLIF(ABS(sls_quantity), 0)
             ELSE sls_price
        END AS sls_price,
        -- flag dihitung dari nilai MENTAH bronze (bukan hasil cleaning)
        CASE WHEN sls_sales IS NULL OR sls_sales <= 0
               OR sls_sales IS DISTINCT FROM sls_quantity * sls_price
             THEN TRUE
             ELSE FALSE
        END AS dwh_is_sales_invalid
    FROM bronze.crm_sales_details;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   Rows inserted : %', v_rows;
    RAISE NOTICE '   Duration      : % detik', ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    RAISE NOTICE '------------------------------------------------';
    RAISE NOTICE 'Loading ERP Tables';
    RAISE NOTICE '------------------------------------------------';

    -- ---------------------------------------------------------------
    -- silver.erp_cust_az12
    -- ---------------------------------------------------------------
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & insert: silver.erp_cust_az12';
    TRUNCATE TABLE silver.erp_cust_az12;
    INSERT INTO silver.erp_cust_az12 (cid, bdate, gen)
    SELECT
        CASE WHEN cid LIKE 'NAS%' THEN SUBSTR(cid, 4)
             ELSE cid
        END AS cid,
        CASE WHEN bdate > CURRENT_DATE THEN CURRENT_DATE
             ELSE bdate
        END AS bdate,
        CASE WHEN TRIM(UPPER(gen)) IN ('MALE', 'M')   THEN 'Male'
             WHEN TRIM(UPPER(gen)) IN ('FEMALE', 'F') THEN 'Female'
             ELSE 'n/a'
        END AS gen
    FROM bronze.erp_cust_az12;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   Rows inserted : %', v_rows;
    RAISE NOTICE '   Duration      : % detik', ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    -- ---------------------------------------------------------------
    -- silver.erp_loc_a101
    -- ---------------------------------------------------------------
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & insert: silver.erp_loc_a101';
    TRUNCATE TABLE silver.erp_loc_a101;
    INSERT INTO silver.erp_loc_a101 (cid, cntry)
    SELECT
        REPLACE(cid, '-', '') AS cid,
        CASE WHEN TRIM(cntry) = 'DE'                     THEN 'Germany'
             WHEN TRIM(cntry) IN ('US', 'USA')           THEN 'United States'
             WHEN TRIM(cntry) IS NULL OR TRIM(cntry) = '' THEN 'n/a'
             ELSE TRIM(cntry)
        END AS cntry
    FROM bronze.erp_loc_a101;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   Rows inserted : %', v_rows;
    RAISE NOTICE '   Duration      : % detik', ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    -- ---------------------------------------------------------------
    -- silver.erp_px_cat_g1v2
    -- ---------------------------------------------------------------
    v_start := clock_timestamp();
    RAISE NOTICE '>> Truncate & insert: silver.erp_px_cat_g1v2';
    TRUNCATE TABLE silver.erp_px_cat_g1v2;
    INSERT INTO silver.erp_px_cat_g1v2 (id, cat, subcat, maintenance)
    SELECT
        id,
        TRIM(cat)         AS cat,
        TRIM(subcat)      AS subcat,
        TRIM(maintenance) AS maintenance
    FROM bronze.erp_px_cat_g1v2;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RAISE NOTICE '   Rows inserted : %', v_rows;
    RAISE NOTICE '   Duration      : % detik', ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);

    RAISE NOTICE '================================================';
    RAISE NOTICE 'Loading Silver Layer selesai';
    RAISE NOTICE '   Total duration: % detik', ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_batch_start)::numeric, 3);
    RAISE NOTICE '================================================';

EXCEPTION
    WHEN OTHERS THEN
        RAISE NOTICE '================================================';
        RAISE NOTICE 'ERROR saat loading Silver Layer';
        RAISE NOTICE 'Error message : %', SQLERRM;
        RAISE NOTICE 'Error state   : %', SQLSTATE;
        RAISE NOTICE '================================================';
        RAISE;
END;
$$;
