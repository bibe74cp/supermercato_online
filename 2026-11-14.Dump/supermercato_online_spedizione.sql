-- MySQL dump 10.13  Distrib 8.0.43, for Win64 (x86_64)
--
-- Host: 127.0.0.1    Database: supermercato_online
-- ------------------------------------------------------
-- Server version	8.0.43

/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!50503 SET NAMES utf8 */;
/*!40103 SET @OLD_TIME_ZONE=@@TIME_ZONE */;
/*!40103 SET TIME_ZONE='+00:00' */;
/*!40014 SET @OLD_UNIQUE_CHECKS=@@UNIQUE_CHECKS, UNIQUE_CHECKS=0 */;
/*!40014 SET @OLD_FOREIGN_KEY_CHECKS=@@FOREIGN_KEY_CHECKS, FOREIGN_KEY_CHECKS=0 */;
/*!40101 SET @OLD_SQL_MODE=@@SQL_MODE, SQL_MODE='NO_AUTO_VALUE_ON_ZERO' */;
/*!40111 SET @OLD_SQL_NOTES=@@SQL_NOTES, SQL_NOTES=0 */;

--
-- Table structure for table `spedizione`
--

DROP TABLE IF EXISTS `spedizione`;
/*!40101 SET @saved_cs_client     = @@character_set_client */;
/*!50503 SET character_set_client = utf8mb4 */;
CREATE TABLE `spedizione` (
  `id_spedizione` bigint unsigned NOT NULL AUTO_INCREMENT,
  `id_ordine` int NOT NULL,
  `id_indirizzo` bigint DEFAULT NULL,
  `codice_tracking` varchar(50) DEFAULT NULL,
  `data_spedizione` datetime DEFAULT NULL,
  `data_consegna_prevista` date DEFAULT NULL,
  `data_consegna_effettiva` date DEFAULT NULL,
  `stato_spedizione` enum('in preparazione','spedita','in transito','consegnata','ritardo','annullata') NOT NULL DEFAULT 'in preparazione',
  `costo_spedizione` decimal(10,2) NOT NULL DEFAULT '0.00',
  PRIMARY KEY (`id_spedizione`),
  KEY `fk_spedizione_ordine` (`id_ordine`),
  KEY `fk_spedizione_indirizzo` (`id_indirizzo`),
  CONSTRAINT `fk_spedizione_indirizzo` FOREIGN KEY (`id_indirizzo`) REFERENCES `indirizzo_spedizione` (`id_indirizzo`) ON DELETE SET NULL ON UPDATE CASCADE,
  CONSTRAINT `fk_spedizione_ordine` FOREIGN KEY (`id_ordine`) REFERENCES `ordine` (`id_ordine`) ON DELETE CASCADE ON UPDATE CASCADE
) ENGINE=InnoDB AUTO_INCREMENT=5 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
/*!40101 SET character_set_client = @saved_cs_client */;

--
-- Dumping data for table `spedizione`
--

LOCK TABLES `spedizione` WRITE;
/*!40000 ALTER TABLE `spedizione` DISABLE KEYS */;
INSERT INTO `spedizione` VALUES (1,1,1,'TRK001','2025-11-30 09:00:00',NULL,NULL,'in preparazione',2.50),(2,2,1,'TRK002','2025-12-01 10:00:00',NULL,NULL,'in preparazione',2.50),(3,3,2,'TRK003','2025-11-30 12:00:00',NULL,NULL,'in preparazione',3.00),(4,4,2,'TRK004','2025-12-01 14:00:00',NULL,NULL,'in preparazione',3.00);
/*!40000 ALTER TABLE `spedizione` ENABLE KEYS */;
UNLOCK TABLES;
/*!40103 SET TIME_ZONE=@OLD_TIME_ZONE */;

/*!40101 SET SQL_MODE=@OLD_SQL_MODE */;
/*!40014 SET FOREIGN_KEY_CHECKS=@OLD_FOREIGN_KEY_CHECKS */;
/*!40014 SET UNIQUE_CHECKS=@OLD_UNIQUE_CHECKS */;
/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
/*!40111 SET SQL_NOTES=@OLD_SQL_NOTES */;

-- Dump completed on 2026-11-14 17:17:58
