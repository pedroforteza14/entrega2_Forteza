-- =========================================================
-- PROYECTO FINAL - ENTREGA 2 (VERSIÓN OPTIMIZADA)
-- Autor: Pedro Forteza
-- Base de Datos: Gestion de Restaurante
-- =========================================================

-- ==========================
-- CREACIÓN DE BASE DE DATOS
-- ==========================
DROP DATABASE IF EXISTS gestion_restaurante;
CREATE DATABASE gestion_restaurante CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE gestion_restaurante;

-- ==========================
-- TABLAS PRINCIPALES
-- ==========================

-- Tabla de clientes
CREATE TABLE clientes (
    id_cliente INT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    email VARCHAR(100) UNIQUE,
    telefono VARCHAR(50),
    fecha_registro DATE DEFAULT (CURRENT_DATE),
    INDEX idx_nombre (nombre)
);

-- Tabla de productos
CREATE TABLE productos (
    id_producto INT AUTO_INCREMENT PRIMARY KEY,
    nombre VARCHAR(100) NOT NULL,
    precio DECIMAL(10,2) NOT NULL CHECK (precio >= 0),
    stock INT NOT NULL CHECK (stock >= 0),
    INDEX idx_nombre_producto (nombre)
);

-- Tabla de pedidos (SIN campo total → se calcula dinámicamente)
CREATE TABLE pedidos (
    id_pedido INT AUTO_INCREMENT PRIMARY KEY,
    id_cliente INT NOT NULL,
    fecha DATE DEFAULT (CURRENT_DATE),
    FOREIGN KEY (id_cliente) REFERENCES clientes(id_cliente) ON DELETE RESTRICT,
    INDEX idx_pedidos_cliente (id_cliente),
    INDEX idx_fecha (fecha)
);

-- Tabla de detalles de pedido
CREATE TABLE detalle_pedido (
    id_detalle INT AUTO_INCREMENT PRIMARY KEY,
    id_pedido INT NOT NULL,
    id_producto INT NOT NULL,
    cantidad INT NOT NULL CHECK (cantidad > 0),
    subtotal DECIMAL(10,2) NOT NULL CHECK (subtotal >= 0),
    FOREIGN KEY (id_pedido) REFERENCES pedidos(id_pedido) ON DELETE CASCADE,
    FOREIGN KEY (id_producto) REFERENCES productos(id_producto) ON DELETE RESTRICT,
    INDEX idx_detalle_pedido (id_pedido),
    INDEX idx_detalle_producto (id_producto)
);

-- ==========================
-- INSERCIÓN DE DATOS DE PRUEBA
-- ==========================

INSERT INTO clientes (nombre, email, telefono) VALUES
('Pedro Forteza', 'pedro@email.com', '123456789'),
('Ana López', 'ana@email.com', '789012345'),
('Carlos Pérez', 'carlos@email.com', '345678901'),
('María González', 'maria@email.com', '567890123');

INSERT INTO productos (nombre, precio, stock) VALUES
('Pizza Margarita', 3500.00, 20),
('Empanadas (docena)', 1200.00, 50),
('Gaseosa 1.5L', 900.00, 30),
('Hamburguesa Clásica', 2500.00, 25),
('Agua Mineral', 600.00, 40),
('Cerveza Artesanal', 1800.00, 15);

-- ==========================
-- FUNCIÓN: Calcular total de un pedido
-- ==========================
DELIMITER //
CREATE FUNCTION fn_total_pedido(p_id_pedido INT)
RETURNS DECIMAL(10,2)
DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE total DECIMAL(10,2) DEFAULT 0;
    SELECT COALESCE(SUM(subtotal), 0) INTO total
    FROM detalle_pedido
    WHERE id_pedido = p_id_pedido;
    RETURN total;
END //
DELIMITER ;

-- ==========================
-- STORED PROCEDURE: Crear pedido vacío
-- ==========================
DELIMITER //
CREATE PROCEDURE sp_crear_pedido(IN p_id_cliente INT)
BEGIN
    INSERT INTO pedidos (id_cliente, fecha)
    VALUES (p_id_cliente, CURDATE());
    
    -- Devuelve el ID del pedido creado
    SELECT LAST_INSERT_ID() AS nuevo_pedido_id;
END //
DELIMITER ;

-- ==========================
-- TRIGGER 1: Validar stock antes de insertar detalle
-- ==========================
DELIMITER //
CREATE TRIGGER trg_before_insert_detalle
BEFORE INSERT ON detalle_pedido
FOR EACH ROW
BEGIN
    DECLARE stock_disponible INT;
    
    SELECT stock INTO stock_disponible
    FROM productos
    WHERE id_producto = NEW.id_producto
    FOR UPDATE;
    
    IF stock_disponible IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Producto no encontrado';
    ELSEIF stock_disponible < NEW.cantidad THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Stock insuficiente. Disponible: ' + CAST(stock_disponible AS CHAR);
    END IF;
    
    -- Calcular subtotal automáticamente
    SET NEW.subtotal = NEW.cantidad * (
        SELECT precio FROM productos WHERE id_producto = NEW.id_producto
    );
END //
DELIMITER ;

-- ==========================
-- TRIGGER 2
-- ==========================
DELIMITER //
CREATE TRIGGER trg_after_insert_detalle
AFTER INSERT ON detalle_pedido
FOR EACH ROW
BEGIN
    UPDATE productos
    SET stock = stock - NEW.cantidad
    WHERE id_producto = NEW.id_producto;
END //
DELIMITER ;

-- ==========================
-- VISTA 1:
-- ==========================
CREATE OR REPLACE VIEW vw_clientes_resumen AS
SELECT 
    c.id_cliente,
    c.nombre AS cliente,
    c.email,
    c.telefono,
    COUNT(p.id_pedido) AS total_pedidos,
    COALESCE(SUM(fn_total_pedido(p.id_pedido)), 0) AS gasto_total
FROM clientes c
LEFT JOIN pedidos p ON c.id_cliente = p.id_cliente
GROUP BY c.id_cliente, c.nombre, c.email, c.telefono
ORDER BY gasto_total DESC;

-- ==========================
-- VISTA 2
-- ==========================
CREATE OR REPLACE VIEW vw_stock_bajo AS
SELECT 
    id_producto,
    nombre AS producto,
    stock,
    '¡REPONER!' AS alerta
FROM productos
WHERE stock < 10
ORDER BY stock ASC;

-- ==========================
-- VISTA 3
-- ==========================
CREATE OR REPLACE VIEW vw_detalles_completos AS
SELECT 
    p.id_pedido,
    p.fecha,
    c.nombre AS cliente,
    pr.nombre AS producto,
    d.cantidad,
    d.subtotal,
    fn_total_pedido(p.id_pedido) AS total_pedido
FROM detalle_pedido d
JOIN pedidos p ON d.id_pedido = p.id_pedido
JOIN clientes c ON p.id_cliente = c.id_cliente
JOIN productos pr ON d.id_producto = pr.id_producto
ORDER BY p.id_pedido, d.id_detalle;

-- ==========================
-- PRUEBAS DE FUNCIONAMIENTO
-- ==========================

-- 1. Crear pedido para Pedro
CALL sp_crear_pedido(1);

-- 2. Agregar productos al pedido 1
INSERT INTO detalle_pedido (id_pedido, id_producto, cantidad) VALUES
(1, 1, 2),  -- 2 Pizzas → subtotal = 7000
(1, 2, 1),  -- 1 docena empanadas → 1200
(1, 3, 3);  -- 3 gaseosas → 2700

-- 3. Ver stock actualizado
SELECT nombre, stock FROM productos WHERE id_producto IN (1,2,3);

-- 4. Ver total del pedido (usando función)
SELECT fn_total_pedido(1) AS total_pedido_1;

-- 5. Ver resumen de clientes
SELECT * FROM vw_clientes_resumen;

-- 6. Ver productos con bajo stock
SELECT * FROM vw_stock_bajo;

-- 7. Ver detalles completos
SELECT * FROM vw_detalles_completos;

-- 8. Prueba de error: intentar pedir más de lo disponible
-- INSERT INTO detalle_pedido (id_pedido, id_producto, cantidad) VALUES (1, 1, 25);
-- → Debe fallar con "Stock insuficiente"

-- 9. Crear otro pedido para Ana
CALL sp_crear_pedido(2);
INSERT INTO detalle_pedido (id_pedido, id_producto, cantidad) VALUES
(2, 4, 1),  -- Hamburguesa
(2, 5, 2);  -- 2 aguas

SELECT fn_total_pedido(2) AS total_pedido_ana;

-- ==========================
-- CONSULTAS ÚTILES ADICIONALES
-- ==========================

-- Top 3 productos más vendidos
SELECT 
    pr.nombre,
    SUM(d.cantidad) AS unidades_vendidas,
    SUM(d.subtotal) AS ingresos
FROM detalle_pedido d
JOIN productos pr ON d.id_producto = pr.id_producto
GROUP BY pr.id_producto, pr.nombre
ORDER BY unidades_vendidas DESC
LIMIT 3;

-- Pedidos del día actual
SELECT * FROM vw_detalles_completos
WHERE fecha = CURDATE();

-- =========================================================
-- FIN DEL SCRIPT - ¡LISTO PARA ENTREGAR!
-- =========================================================