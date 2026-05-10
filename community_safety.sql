CREATE DATABASE community_safety;
USE community_safety;

CREATE TABLE users (
    user_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    role ENUM('citizen','admin','authority') DEFAULT 'citizen',
    reliability_score FLOAT DEFAULT 50,
    total_reports INT DEFAULT 0,
    fake_reports INT DEFAULT 0,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE categories (
    category_id INT AUTO_INCREMENT PRIMARY KEY,
    category_name VARCHAR(100) UNIQUE NOT NULL,
    base_severity INT CHECK (base_severity BETWEEN 1 AND 5)
);

INSERT INTO categories (category_name, base_severity) 
VALUES ('Theft',3),
('Harassment',4),
('Suspicious Activity',2),
('Accident',2),
('Violence',5);

CREATE TABLE wards (
    ward_id INT AUTO_INCREMENT PRIMARY KEY,
    ward_name VARCHAR(100) UNIQUE NOT NULL,
    current_safety_index FLOAT DEFAULT 100
);

INSERT INTO wards (ward_name) VALUES
('Sector 21'),
('MG Road'),
('City Center'),
('Railway Colony'),
('Old Town');

CREATE TABLE incidents (
    incident_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT,
    category_id INT,
    ward_id INT,
    description TEXT,
    latitude DECIMAL(9,6),
    longitude DECIMAL(9,6),
    severity INT CHECK (severity BETWEEN 1 AND 5),
    status ENUM('pending','verified','fake') DEFAULT 'pending',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id),
    FOREIGN KEY (category_id) REFERENCES categories(category_id),
    FOREIGN KEY (ward_id) REFERENCES wards(ward_id)
);

CREATE TABLE trust_logs (
    log_id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT,
    incident_id INT,
    action ENUM('report','verified','fake_flag'),
    impact_score FLOAT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(user_id),
    FOREIGN KEY (incident_id) REFERENCES incidents(incident_id)
);

INSERT INTO users (name,email,role)
VALUES
('Rahul','rahul@gmail.com','citizen'),
('Priya','priya@gmail.com','citizen'),
('Aman','aman@gmail.com','citizen'),
('Neha','neha@gmail.com','citizen'),
('Rohit','rohit@gmail.com','citizen'),
('Simran','simran@gmail.com','citizen'),
('Vikas','vikas@gmail.com','citizen'),
('Karan','karan@gmail.com','citizen'),
('Pooja','pooja@gmail.com','citizen'),
('Inspector Singh','inspector@gmail.com','authority');

INSERT INTO incidents
(user_id, category_id, ward_id, description, latitude, longitude, severity, status, created_at)
SELECT
    FLOOR(1 + (RAND()*10)) AS user_id,
    FLOOR(1 + (RAND()*5)) AS category_id,
    FLOOR(1 + (RAND()*5)) AS ward_id,
    'Auto generated incident' AS description,
    ROUND(28.70 + (RAND()/100),6) AS latitude,
    ROUND(77.10 + (RAND()/100),6) AS longitude,
    FLOOR(1 + (RAND()*5)) AS severity,
    ELT(FLOOR(1 + (RAND()*3)), 'pending','verified','fake') AS status,
    NOW() - INTERVAL FLOOR(RAND()*30) DAY AS created_at
FROM 
(SELECT 0 N UNION SELECT 1 UNION SELECT 2 UNION SELECT 3 UNION SELECT 4
 UNION SELECT 5 UNION SELECT 6 UNION SELECT 7 UNION SELECT 8 UNION SELECT 9) a,
(SELECT 0 N UNION SELECT 1 UNION SELECT 2 UNION SELECT 3 UNION SELECT 4
 UNION SELECT 5 UNION SELECT 6 UNION SELECT 7 UNION SELECT 8 UNION SELECT 9) b,
(SELECT 0 N UNION SELECT 1 UNION SELECT 2 UNION SELECT 3 UNION SELECT 4) c;


### CALCULATE TOTAL INCIDENTS.

SELECT COUNT(*) AS total_incidents FROM incidents;

### VERIFIED INCIDENTS COUNT.

SELECT COUNT(*) 
FROM incidents
WHERE status='verified';

### WARD WISE RISK SCORE.

SELECT 
w.ward_name,
COUNT(i.incident_id) AS total_incidents,
AVG(i.severity) AS avg_severity,
COUNT(i.incident_id) * AVG(i.severity) AS risk_score
FROM incidents i
JOIN wards w ON i.ward_id = w.ward_id
WHERE i.status='verified'
GROUP BY w.ward_name;

### WHICH USER HAVE HIGH/MANY FAKE REPORT.

SELECT user_id, COUNT(*) AS fake_count
FROM incidents
WHERE status='fake'
GROUP BY user_id
ORDER BY fake_count DESC
LIMIT 1;

### LAST 7 DAYS INCIDENTS.

SELECT *
FROM incidents
WHERE created_at >= NOW() - INTERVAL 7 DAY;

### HIGH RISK WARDS (AVERAGE > 3).

SELECT 
w.ward_name,
AVG(i.severity) AS avg_severity
FROM incidents i
JOIN wards w ON i.ward_id = w.ward_id
WHERE i.status='verified'
GROUP BY w.ward_name
HAVING AVG(i.severity) > 3;

### USER RELIABILITY UPDATE SIMULATION.

UPDATE users
SET reliability_score = reliability_score - 5,
fake_reports = fake_reports + 1
WHERE user_id = 3;

## TRIGGER: on increase in incident increase user total report.

DELIMITER $$

CREATE TRIGGER after_incident_insert
AFTER INSERT ON incidents
FOR EACH ROW
BEGIN

    UPDATE users
    SET total_reports = total_reports + 1
    WHERE user_id = NEW.user_id;

    INSERT INTO trust_logs(user_id, incident_id, action, impact_score)
    VALUES (NEW.user_id, NEW.incident_id, 'report', 1);

END$$

DELIMITER ;

## TRIGGER: if incident was fake then reduce trust score.

DELIMITER $$

CREATE TRIGGER after_fake_update
AFTER UPDATE ON incidents
FOR EACH ROW
BEGIN

IF NEW.status = 'fake' THEN

    UPDATE users
    SET reliability_score = reliability_score - 10,
        fake_reports = fake_reports + 1
    WHERE user_id = NEW.user_id;

    INSERT INTO trust_logs(user_id, incident_id, action, impact_score)
    VALUES (NEW.user_id, NEW.incident_id, 'fake_flag', -10);

END IF;

END$$

DELIMITER ;

## if verified incident then increase trust score.

DELIMITER $$

CREATE TRIGGER after_verified_update
AFTER UPDATE ON incidents
FOR EACH ROW
BEGIN

IF NEW.status = 'verified' THEN

    UPDATE users
    SET reliability_score = reliability_score + 5
    WHERE user_id = NEW.user_id;

    INSERT INTO trust_logs(user_id, incident_id, action, impact_score)
    VALUES (NEW.user_id, NEW.incident_id, 'verified', 5);

END IF;

END$$

DELIMITER ;

## TRIGGER: ward safety index auto update.

DELIMITER $$

CREATE TRIGGER update_ward_safety
AFTER UPDATE ON incidents
FOR EACH ROW
BEGIN

UPDATE wards w
SET current_safety_index = 
100 - (
    SELECT COUNT(*) * AVG(severity)
    FROM incidents
    WHERE ward_id = NEW.ward_id
    AND status = 'verified'
)
WHERE w.ward_id = NEW.ward_id;

END$$

DELIMITER ;

## TRIGGER: auto block suspicious user.

SET SQL_SAFE_UPDATES = 0;

UPDATE users
SET role = 'blocked'
WHERE reliability_score < 20;

## TRIGGER: Stored Procedure - Full Risk Recalculation.

DELIMITER $$

CREATE PROCEDURE recalculate_risk()
BEGIN

UPDATE wards w
SET current_safety_index =
100 - (
    SELECT COUNT(*) * AVG(severity)
    FROM incidents i
    WHERE i.ward_id = w.ward_id
    AND i.status = 'verified'
);

END$$

DELIMITER ;


