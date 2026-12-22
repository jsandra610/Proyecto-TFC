CREATE DATABASE IF NOT EXISTS observabilidad_prod
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE observabilidad_prod;

CREATE TABLE IF NOT EXISTS servicios (
  id INT AUTO_INCREMENT PRIMARY KEY,
  nombre VARCHAR(100) NOT NULL,
  endpoint VARCHAR(255) NOT NULL,
  estado VARCHAR(20) NOT NULL DEFAULT 'activo',
  actualizado_en TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS registro_transacciones (
  id INT AUTO_INCREMENT PRIMARY KEY,
  origen VARCHAR(100) NOT NULL,
  detalle VARCHAR(255) NOT NULL,
  fecha_registro TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

INSERT INTO servicios (nombre, endpoint, estado)
VALUES ('SRV-WEB-PROD Nginx', 'http://10.4.100.20', 'activo');

INSERT INTO registro_transacciones (origen, detalle)
VALUES ('init', 'Registro inicial de auditoria RPO - Core MVP');
