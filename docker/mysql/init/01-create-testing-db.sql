-- DEMO: тестовая БД для phpunit / artisan test (service_g_db_testing).
-- Основная БД service_g_db и пользователь service_g создаются через MYSQL_* env в compose.
CREATE DATABASE IF NOT EXISTS `service_g_db_testing`
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

GRANT ALL PRIVILEGES ON `service_g_db`.* TO 'service_g'@'%';
GRANT ALL PRIVILEGES ON `service_g_db_testing`.* TO 'service_g'@'%';
FLUSH PRIVILEGES;
