/*
===============================================================================
 Stored Procedure : silver.check_silver()
 Tujuan           : Quality check tabel Silver setelah load.
                    Tiap check menghitung jumlah baris yang bermasalah:
                      0 baris           -> PASS
                      > 0, level WARN   -> WARN  (data deskriptif: teks belum
                                           di-trim, kode tak dikenal, tanggal
                                           NULL, id ERP yang tak nyambung)
                      > 0, level ERROR  -> FAIL  (angka/kunci: NULL/duplikat
                                           key, sales <> qty*price, uang <= 0,
                                           end_dt < start_dt, baris hilang
                                           dibanding bronze, FK yatim)
                      level INFO        -> cuma info, tidak pernah gagal
                    Di akhir ada ringkasan; kalau ada FAIL, procedure
                    RAISE EXCEPTION supaya kelihatan gagal.
 Cara pakai       : CALL silver.load_silver();
                    CALL silver.check_silver();
 Catatan DBeaver  : jalankan blok CREATE sebagai satu statement (Ctrl+Enter
                    atau Alt+X). Hasil ada di tab Output (Ctrl+Shift+O).
 Nambah check     : tambah satu baris di daftar VALUES di bawah:
                    (no, 'tabel', 'ERROR'/'WARN'/'INFO', 'deskripsi',
                     $q$ query yang mengembalikan JUMLAH baris bermasalah $q$)
===============================================================================
*/
CREATE OR REPLACE PROCEDURE silver.check_silver()
LANGUAGE plpgsql
AS $$
DECLARE
    r          RECORD;
    v_cnt      BIGINT;
    v_tbl      TEXT := '';
    v_pass     INT := 0;
    v_warn     INT := 0;
    v_fail     INT := 0;
    v_info     INT := 0;
    v_start    TIMESTAMP := clock_timestamp();
BEGIN
    RAISE NOTICE '================================================';
    RAISE NOTICE 'Quality Check Silver Layer';
    RAISE NOTICE '================================================';

    FOR r IN
        SELECT * FROM (VALUES
        -- ======================== crm_cust_info ========================
        (101, 'crm_cust_info', 'ERROR', 'cst_id NULL atau duplikat',
         $q$ SELECT COUNT(*) FROM (SELECT cst_id FROM silver.crm_cust_info
             GROUP BY cst_id HAVING COUNT(*) > 1 OR cst_id IS NULL) x $q$),
        (102, 'crm_cust_info', 'ERROR', 'jumlah baris <> cst_id unik di bronze',
         $q$ SELECT ABS((SELECT COUNT(DISTINCT cst_id) FROM bronze.crm_cust_info WHERE cst_id IS NOT NULL)
                      - (SELECT COUNT(*) FROM silver.crm_cust_info)) $q$),
        (103, 'crm_cust_info', 'WARN',  'cst_key / nama belum di-trim',
         $q$ SELECT COUNT(*) FROM silver.crm_cust_info
             WHERE cst_key <> TRIM(cst_key) OR cst_firstname <> TRIM(cst_firstname)
                OR cst_lastname <> TRIM(cst_lastname) $q$),
        (104, 'crm_cust_info', 'WARN',  'marital_status di luar Single/Married/n/a',
         $q$ SELECT COUNT(*) FROM silver.crm_cust_info
             WHERE cst_marital_status IS NULL OR cst_marital_status NOT IN ('Single','Married','n/a') $q$),
        (105, 'crm_cust_info', 'WARN',  'gndr di luar Male/Female/n/a',
         $q$ SELECT COUNT(*) FROM silver.crm_cust_info
             WHERE cst_gndr IS NULL OR cst_gndr NOT IN ('Male','Female','n/a') $q$),

        -- ======================== crm_prd_info =========================
        (201, 'crm_prd_info', 'ERROR', 'prd_id NULL atau duplikat',
         $q$ SELECT COUNT(*) FROM (SELECT prd_id FROM silver.crm_prd_info
             GROUP BY prd_id HAVING COUNT(*) > 1 OR prd_id IS NULL) x $q$),
        (202, 'crm_prd_info', 'ERROR', 'jumlah baris <> bronze',
         $q$ SELECT ABS((SELECT COUNT(*) FROM bronze.crm_prd_info)
                      - (SELECT COUNT(*) FROM silver.crm_prd_info)) $q$),
        (203, 'crm_prd_info', 'ERROR', 'prd_cost NULL atau negatif',
         $q$ SELECT COUNT(*) FROM silver.crm_prd_info WHERE prd_cost IS NULL OR prd_cost < 0 $q$),
        (204, 'crm_prd_info', 'ERROR', 'prd_end_dt < prd_start_dt',
         $q$ SELECT COUNT(*) FROM silver.crm_prd_info WHERE prd_end_dt < prd_start_dt $q$),
        (205, 'crm_prd_info', 'WARN',  'prd_line di luar daftar',
         $q$ SELECT COUNT(*) FROM silver.crm_prd_info
             WHERE prd_line IS NULL OR prd_line NOT IN ('Mountain','Road','Other Sales','Touring','n/a') $q$),
        (206, 'crm_prd_info', 'WARN',  'prd_key / prd_nm belum di-trim',
         $q$ SELECT COUNT(*) FROM silver.crm_prd_info
             WHERE prd_key <> TRIM(prd_key) OR prd_nm <> TRIM(prd_nm) $q$),
        (207, 'crm_prd_info', 'WARN',  'prd_start_dt NULL',
         $q$ SELECT COUNT(*) FROM silver.crm_prd_info WHERE prd_start_dt IS NULL $q$),
        (208, 'crm_prd_info', 'WARN',  'prd_cat_id tidak ada di erp_px_cat_g1v2',
         $q$ SELECT COUNT(*) FROM silver.crm_prd_info p
             WHERE NOT EXISTS (SELECT 1 FROM silver.erp_px_cat_g1v2 c WHERE c.id = p.prd_cat_id) $q$),

        -- ====================== crm_sales_details ======================
        (301, 'crm_sales_details', 'ERROR', 'jumlah baris <> bronze',
         $q$ SELECT ABS((SELECT COUNT(*) FROM bronze.crm_sales_details)
                      - (SELECT COUNT(*) FROM silver.crm_sales_details)) $q$),
        (302, 'crm_sales_details', 'ERROR', 'sales/quantity/price NULL atau <= 0',
         $q$ SELECT COUNT(*) FROM silver.crm_sales_details
             WHERE sls_sales IS NULL OR sls_sales <= 0
                OR sls_quantity IS NULL OR sls_quantity <= 0
                OR sls_price IS NULL OR sls_price <= 0 $q$),
        (303, 'crm_sales_details', 'ERROR', 'sales <> quantity * price',
         $q$ SELECT COUNT(*) FROM silver.crm_sales_details
             WHERE sls_sales <> sls_quantity * sls_price $q$),
        (304, 'crm_sales_details', 'ERROR', 'sls_prd_key tidak ada di crm_prd_info',
         $q$ SELECT COUNT(*) FROM silver.crm_sales_details s
             WHERE NOT EXISTS (SELECT 1 FROM silver.crm_prd_info p WHERE p.prd_key = s.sls_prd_key) $q$),
        (305, 'crm_sales_details', 'ERROR', 'sls_cust_id tidak ada di crm_cust_info',
         $q$ SELECT COUNT(*) FROM silver.crm_sales_details s
             WHERE NOT EXISTS (SELECT 1 FROM silver.crm_cust_info c WHERE c.cst_id = s.sls_cust_id) $q$),
        (306, 'crm_sales_details', 'WARN',  'order/ship/due date NULL',
         $q$ SELECT COUNT(*) FROM silver.crm_sales_details
             WHERE sls_order_dt IS NULL OR sls_ship_dt IS NULL OR sls_due_dt IS NULL $q$),
        (307, 'crm_sales_details', 'WARN',  'order_dt > ship_dt atau > due_dt',
         $q$ SELECT COUNT(*) FROM silver.crm_sales_details
             WHERE sls_order_dt > sls_ship_dt OR sls_order_dt > sls_due_dt $q$),
        (308, 'crm_sales_details', 'INFO',  'baris yang dibetulkan (dwh_is_sales_invalid)',
         $q$ SELECT COUNT(*) FROM silver.crm_sales_details WHERE dwh_is_sales_invalid $q$),

        -- ======================== erp_cust_az12 ========================
        (401, 'erp_cust_az12', 'ERROR', 'cid NULL atau duplikat',
         $q$ SELECT COUNT(*) FROM (SELECT cid FROM silver.erp_cust_az12
             GROUP BY cid HAVING COUNT(*) > 1 OR cid IS NULL) x $q$),
        (402, 'erp_cust_az12', 'ERROR', 'jumlah baris <> bronze',
         $q$ SELECT ABS((SELECT COUNT(*) FROM bronze.erp_cust_az12)
                      - (SELECT COUNT(*) FROM silver.erp_cust_az12)) $q$),
        (403, 'erp_cust_az12', 'WARN',  'cid tidak ada di crm_cust_info.cst_key',
         $q$ SELECT COUNT(*) FROM silver.erp_cust_az12 e
             WHERE NOT EXISTS (SELECT 1 FROM silver.crm_cust_info c WHERE c.cst_key = e.cid) $q$),
        (404, 'erp_cust_az12', 'WARN',  'bdate di masa depan atau < 1924',
         $q$ SELECT COUNT(*) FROM silver.erp_cust_az12
             WHERE bdate > CURRENT_DATE OR bdate < DATE '1924-01-01' $q$),
        (405, 'erp_cust_az12', 'WARN',  'gen di luar Male/Female/n/a',
         $q$ SELECT COUNT(*) FROM silver.erp_cust_az12
             WHERE gen IS NULL OR gen NOT IN ('Male','Female','n/a') $q$),

        -- ======================== erp_loc_a101 =========================
        (501, 'erp_loc_a101', 'ERROR', 'cid NULL atau duplikat',
         $q$ SELECT COUNT(*) FROM (SELECT cid FROM silver.erp_loc_a101
             GROUP BY cid HAVING COUNT(*) > 1 OR cid IS NULL) x $q$),
        (502, 'erp_loc_a101', 'ERROR', 'jumlah baris <> bronze',
         $q$ SELECT ABS((SELECT COUNT(*) FROM bronze.erp_loc_a101)
                      - (SELECT COUNT(*) FROM silver.erp_loc_a101)) $q$),
        (503, 'erp_loc_a101', 'WARN',  'cid tidak ada di crm_cust_info.cst_key',
         $q$ SELECT COUNT(*) FROM silver.erp_loc_a101 l
             WHERE NOT EXISTS (SELECT 1 FROM silver.crm_cust_info c WHERE c.cst_key = l.cid) $q$),
        (504, 'erp_loc_a101', 'WARN',  'cntry NULL/kosong/belum di-trim/masih kode',
         $q$ SELECT COUNT(*) FROM silver.erp_loc_a101
             WHERE cntry IS NULL OR cntry = '' OR cntry <> TRIM(cntry)
                OR cntry IN ('DE','US','USA') $q$),

        -- ======================= erp_px_cat_g1v2 =======================
        (601, 'erp_px_cat_g1v2', 'ERROR', 'id NULL atau duplikat',
         $q$ SELECT COUNT(*) FROM (SELECT id FROM silver.erp_px_cat_g1v2
             GROUP BY id HAVING COUNT(*) > 1 OR id IS NULL) x $q$),
        (602, 'erp_px_cat_g1v2', 'ERROR', 'jumlah baris <> bronze',
         $q$ SELECT ABS((SELECT COUNT(*) FROM bronze.erp_px_cat_g1v2)
                      - (SELECT COUNT(*) FROM silver.erp_px_cat_g1v2)) $q$),
        (603, 'erp_px_cat_g1v2', 'WARN',  'cat/subcat/maintenance belum di-trim',
         $q$ SELECT COUNT(*) FROM silver.erp_px_cat_g1v2
             WHERE cat <> TRIM(cat) OR subcat <> TRIM(subcat) OR maintenance <> TRIM(maintenance) $q$),
        (604, 'erp_px_cat_g1v2', 'WARN',  'maintenance di luar Yes/No',
         $q$ SELECT COUNT(*) FROM silver.erp_px_cat_g1v2
             WHERE maintenance IS NULL OR maintenance NOT IN ('Yes','No') $q$)
        ) AS t(no, tbl, lvl, descr, qry)
        ORDER BY no
    LOOP
        -- header tiap ganti tabel
        IF r.tbl <> v_tbl THEN
            v_tbl := r.tbl;
            RAISE NOTICE '------------------------------------------------';
            RAISE NOTICE 'silver.%', v_tbl;
            RAISE NOTICE '------------------------------------------------';
        END IF;

        EXECUTE r.qry INTO v_cnt;

        IF r.lvl = 'INFO' THEN
            v_info := v_info + 1;
            RAISE NOTICE '  [INFO] % : % baris', r.descr, v_cnt;
        ELSIF v_cnt = 0 THEN
            v_pass := v_pass + 1;
            RAISE NOTICE '  [PASS] %', r.descr;
        ELSIF r.lvl = 'WARN' THEN
            v_warn := v_warn + 1;
            RAISE WARNING '  [WARN] % : % baris', r.descr, v_cnt;
        ELSE
            v_fail := v_fail + 1;
            RAISE WARNING '  [FAIL] % : % baris', r.descr, v_cnt;
        END IF;
    END LOOP;

    RAISE NOTICE '================================================';
    RAISE NOTICE 'Ringkasan: PASS = %, WARN = %, FAIL = %, INFO = %', v_pass, v_warn, v_fail, v_info;
    RAISE NOTICE 'Durasi   : % detik', ROUND(EXTRACT(EPOCH FROM clock_timestamp() - v_start)::numeric, 3);
    RAISE NOTICE '================================================';

    IF v_fail > 0 THEN
        RAISE EXCEPTION 'Quality check Silver GAGAL: % check level ERROR tidak lolos', v_fail;
    END IF;
END;
$$;


