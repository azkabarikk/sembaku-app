USE db_web_sembako;

DELIMITER $$

-- Memeriksa setiap mutasi sebelum disimpan ke kartu stok
CREATE TRIGGER IF NOT EXISTS trg_validasi_kartu_stok
BEFORE INSERT ON kartu_stok
FOR EACH ROW
BEGIN
    DECLARE v_barang INT;
    DECLARE v_saldo BIGINT;

    -- Memastikan hanya satu dari jumlah masuk atau keluar yang bernilai positif
    IF NEW.masuk < 0 OR NEW.keluar < 0
       OR (NEW.masuk = 0 AND NEW.keluar = 0)
       OR (NEW.masuk > 0 AND NEW.keluar > 0) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Isi salah satu saja: jumlah masuk atau keluar.';
    END IF;

    -- Mengunci barang agar mutasi barang yang sama diproses bergantian
    SELECT idbarang INTO v_barang FROM barang
    WHERE idbarang = NEW.idbarang FOR UPDATE;

    IF v_barang IS NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Barang tidak ditemukan.';
    END IF;

    -- Mengambil saldo stok terakhir berdasarkan riwayat mutasi barang
    SELECT COALESCE(SUM(masuk - keluar), 0) INTO v_saldo
    FROM kartu_stok WHERE idbarang = v_barang FOR SHARE;

    -- Menghitung saldo setelah transaksi dan menolak stok minus
    SET v_saldo = v_saldo + NEW.masuk - NEW.keluar;
    IF v_saldo < 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stok tidak cukup.';
    END IF;

    -- Menyimpan saldo akhir pada baris kartu stok yang baru
    SET NEW.stock = v_saldo;
END$$

-- Mencatat barang masuk setiap kali satu detail penerimaan disimpan
CREATE TRIGGER IF NOT EXISTS trg_penerimaan_kartu_stok
AFTER INSERT ON detail_penerimaan
FOR EACH ROW
BEGIN
    -- Menggunakan jumlah aktual dan ID penerimaan sebagai referensi
    INSERT INTO kartu_stok (jenis_transaksi, masuk, keluar, idtransaksi, idbarang)
    VALUES ('M', NEW.jumlah_terima, 0, NEW.idpenerimaan, NEW.barang_idbarang);
END$$

-- Mencatat barang keluar setiap kali satu detail penjualan disimpan
CREATE TRIGGER IF NOT EXISTS trg_penjualan_kartu_stok
AFTER INSERT ON detail_penjualan
FOR EACH ROW
BEGIN
    -- Menggunakan jumlah terjual dan ID penjualan sebagai referensi
    INSERT INTO kartu_stok (jenis_transaksi, masuk, keluar, idtransaksi, idbarang)
    VALUES ('J', 0, NEW.jumlah, NEW.penjualan_idpenjualan, NEW.idbarang);
END$$

DELIMITER ;
