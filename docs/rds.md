# Laboratorio 1 · Amazon RDS

El 5 de diciembre de 2026 se reutilizó la instancia del laboratorio anterior. Se verificaron su disponibilidad, el cifrado de almacenamiento, la restricción de acceso y las alertas de presupuesto. La prueba de Streamplay se ejecutó desde DBeaver mediante TLS. [Resultados de E1 y E2 en RDS](../evidencias/demo-rds.md)

| Control | Criterio de aceptación | Evidencia |
| --- | --- | --- |
| Instancia | RDS PostgreSQL 16 o posterior, estado `Available`. Si se debe crear, usar una instancia de laboratorio Single-AZ con cifrado de almacenamiento habilitado. | Estado y configuración en RDS |
| Acceso del equipo | TCP 5432 permitido únicamente para las IP públicas del equipo, cada una en CIDR `/32`. Revisar todos los security groups de la instancia. | Reglas de entrada EC2 |
| Cifrado | Almacenamiento cifrado con KMS. Cliente con CA de RDS y `sslmode=verify-full`. | Configuración de almacenamiento y consulta TLS |
| Presupuesto | Alerta de AWS Budgets con presupuesto mensual acordado por el equipo, destinatario verificado y umbral configurado para el gasto real. | Presupuesto y notificación en Billing and Cost Management |
| Privilegios | Cuenta de carga separada de la cuenta analítica. La cuenta analítica puede consultar la curada y recibe error al intentar modificarla. | Pruebas SQL con el rol de lectura |

Comprobación en la misma conexión usada para la carga:

```sql
SELECT current_database(), current_user, version();
SELECT ssl, version, cipher FROM pg_stat_ssl WHERE pid = pg_backend_pid();
```

Para preparar el rol analítico, un administrador ejecuta `sql/06_rol_analitico.sql` y asigna `streamplay_lectura` a la cuenta de lectura autorizada. Luego comprueba desde esa cuenta que puede ejecutar un SELECT sobre `semana1.consultas_curada` y que falla un UPDATE sobre la misma tabla dentro de una transacción que se revierte.

Referencias oficiales de [cifrado en RDS](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Overview.Encryption.html), [grupos de seguridad de RDS](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Overview.RDSSecurityGroups.html) y [creación de presupuestos](https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-create.html).
