# Plataforma de Observabilidad Corporativa y Plan de Contingencia ante Desastres (DRP)

Trabajo Fin de Ciclo (TFC) — 2.º CFGS en Administración de Sistemas Informáticos en Red (ASIR)  
IES La Marisma (Huelva) | Curso Académico 2026-2027

## 1. Descripción del proyecto

Este repositorio contiene las configuraciones, reglas de alerta, plantillas de paneles y scripts necesarios para desplegar una plataforma de observabilidad proactiva 100 % basada en software libre (**Prometheus, Grafana y Alertmanager con avisos a Telegram**) integrada con un **Plan de Recuperación ante Desastres (DRP)** sobre contenedores LXC en **Proxmox VE**.

El objetivo es sustituir la administración reactiva por la detección temprana de saturación o caídas en un servidor de producción (**Nginx + MariaDB**), midiendo posteriormente en pruebas controladas el **RTO** y el **RPO** reales.

---

## 2. Arquitectura e infraestructura desplegada

El despliegue se ejecuta sobre dos contenedores LXC sin privilegios (`nesting=1`) en el hipervisor Proxmox VE (`marisma001`), comunicados dentro de la red `10.4.0.0/16` y aislados mediante cortafuegos **UFW** (`default deny incoming`):

| Contenedor | SO | IP estática | Recursos | Servicios y puertos |
| :--- | :--- | :--- | :--- | :--- |
| **CT 545 (`SRV-OBSERVABILITY`)** | Debian 12 | `10.4.100.10/16` | 2 vCPU, 2 GB RAM, 20 GB SSD | Prometheus (`:9090`), Grafana (`:3000`), Alertmanager (`127.0.0.1:9093`) |
| **CT 546 (`SRV-WEB-PROD`)** | Ubuntu 24.04 LTS | `10.4.100.20/16` | 1 vCPU, 1 GB RAM, 10 GB Disco | Nginx (`:80`), MariaDB (`127.0.0.1:3306`), `node_exporter` (`:9100`), `blackbox_exporter` (`:9115`), `mysqld_exporter` (`:9104`) |

### Políticas de seguridad (UFW)
- **CT 545:** Permite entrada por `22/tcp`, `3000/tcp` y `9090/tcp` desde la red de gestión/VPN. Alertmanager escucha exclusivamente en `127.0.0.1:9093`.
- **CT 546:** Permite `22/tcp` y `80/tcp`. Los puertos de métricas (`9100/tcp`, `9115/tcp` y `9104/tcp`) están restringidos únicamente a la IP `10.4.100.10`. MariaDB escucha exclusivamente en `127.0.0.1:3306`.

---

## 3. Estructura del repositorio

```text
Proyecto-TFC/
├── README.md
├── .gitignore
├── config/
│   ├── prometheus/
│   │   ├── prometheus.yml
│   │   └── alerts.yml
│   ├── alertmanager/
│   │   └── alertmanager.yml.example
│   ├── exporters/
│   │   └── mysqld_exporter.cnf.example
│   └── grafana/
│       └── dashboard-srv-web-prod.json
├── sql/
│   └── init_observabilidad_prod.sql
└── docs/
    └── arquitectura/
```

---

## 4. Prerrequisitos

- Hipervisor **Proxmox VE 8.x** con dos contenedores LXC configurados con IP estática (`10.4.100.10` y `10.4.100.20`), acceso SSH/VPN y salida a internet para repositorios APT y `https://api.telegram.org` (`443/tcp`).
- Un bot creado en Telegram mediante `@BotFather` para obtener `bot_token` y `chat_id`.
- Se recomienda crear un snapshot previo en Proxmox antes de aplicar cambios en los contenedores.

---

## 5. Guía de despliegue paso a paso (Core MVP)

### Paso 1. Servicios web y base de datos en `SRV-WEB-PROD` (`10.4.100.20`)

Instalar Nginx, MariaDB y los tres recolectores de métricas:

```bash
apt update && apt install -y nginx mariadb-server \
  prometheus-node-exporter prometheus-blackbox-exporter prometheus-mysqld-exporter
```

Cargar el esquema de auditoría RPO (`observabilidad_prod`):

```bash
mariadb < sql/init_observabilidad_prod.sql
```

Crear el usuario SQL de solo lectura para `mysqld_exporter` (principio de mínimo privilegio):

```bash
mariadb -e "CREATE USER IF NOT EXISTS 'exporter'@'127.0.0.1' IDENTIFIED BY 'CAMBIAR_PASSWORD' WITH MAX_USER_CONNECTIONS 3; \
GRANT PROCESS, REPLICATION CLIENT ON *.* TO 'exporter'@'127.0.0.1'; \
GRANT SELECT ON performance_schema.* TO 'exporter'@'127.0.0.1'; \
FLUSH PRIVILEGES;"
```

Copiar la plantilla de credenciales a `/etc/.mysqld_exporter.cnf`, sustituir la contraseña y aplicar permisos restrictivos:

```bash
cp config/exporters/mysqld_exporter.cnf.example /etc/.mysqld_exporter.cnf
chown root:prometheus /etc/.mysqld_exporter.cnf && chmod 640 /etc/.mysqld_exporter.cnf
echo 'ARGS="--config.my-cnf=/etc/.mysqld_exporter.cnf"' > /etc/default/prometheus-mysqld-exporter
systemctl enable --now nginx mariadb prometheus-node-exporter prometheus-blackbox-exporter prometheus-mysqld-exporter
```

Aplicar reglas UFW en `SRV-WEB-PROD`:

```bash
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow from 10.4.100.10 to any port 9100 proto tcp
ufw allow from 10.4.100.10 to any port 9115 proto tcp
ufw allow from 10.4.100.10 to any port 9104 proto tcp
ufw enable
```

### Paso 2. Prometheus y reglas de alerta en `SRV-OBSERVABILITY` (`10.4.100.10`)

Instalar Prometheus y Alertmanager:

```bash
apt update && apt install -y prometheus prometheus-alertmanager
```

Copiar los ficheros de configuración y validar sintaxis antes de reiniciar:

```bash
cp config/prometheus/prometheus.yml /etc/prometheus/prometheus.yml
cp config/prometheus/alerts.yml /etc/prometheus/alerts.yml
promtool check config /etc/prometheus/prometheus.yml
promtool check rules /etc/prometheus/alerts.yml
systemctl enable --now prometheus && systemctl restart prometheus
```

### Paso 3. Alertmanager y Bot de Telegram en `SRV-OBSERVABILITY`

Copiar la plantilla de Alertmanager, rellenar `bot_token` y `chat_id`, proteger el fichero y restringir el servicio a `127.0.0.1:9093`:

```bash
cp config/alertmanager/alertmanager.yml.example /etc/prometheus/alertmanager.yml
# Editar /etc/prometheus/alertmanager.yml con las credenciales reales de Telegram
chown root:prometheus /etc/prometheus/alertmanager.yml && chmod 640 /etc/prometheus/alertmanager.yml
echo 'ARGS="--web.listen-address=127.0.0.1:9093"' > /etc/default/prometheus-alertmanager
amtool check-config /etc/prometheus/alertmanager.yml
systemctl enable --now prometheus-alertmanager && systemctl restart prometheus-alertmanager
```

### Paso 4. Grafana y Dashboard en `SRV-OBSERVABILITY`

Añadir el repositorio oficial e instalar Grafana OSS:

```bash
apt install -y apt-transport-https software-properties-common wget gnupg
mkdir -p /etc/apt/keyrings/
wget -q -O - [https://apt.grafana.com/gpg.key](https://apt.grafana.com/gpg.key) | gpg --dearmor | tee /etc/apt/keyrings/grafana.gpg > /dev/null
echo "deb [signed-by=/etc/apt/keyrings/grafana.gpg] [https://apt.grafana.com](https://apt.grafana.com) stable main" | tee /etc/apt/sources.list.d/grafana.list
apt update && apt install -y grafana
systemctl daemon-reload && systemctl enable --now grafana-server
```

Configurar el panel desde el navegador:
1. Acceder a `http://10.4.100.10:3000` (credenciales iniciales `admin` / `admin` y cambio obligatorio).
2. Ir a **Connections -> Data sources -> Add data source -> Prometheus** y configurar la URL `http://localhost:9090`.
3. Ir a **Dashboards -> New -> Import**, cargar el archivo `config/grafana/dashboard-srv-web-prod.json` y vincular la fuente de datos de Prometheus en `DS_PROMETHEUS`.

---

## 6. Verificación rápida del Core MVP

### En `SRV-WEB-PROD`
```bash
ss -tlnp | grep -E ':(80|3306|9100|9104|9115)\b'
curl -s http://localhost:9104/metrics | grep '^mysql_up'
mariadb -e "SELECT * FROM observabilidad_prod.registro_transacciones;"
```

### En `SRV-OBSERVABILITY`
```bash
ss -tlnp | grep -E ':(3000|9090|9093)\b'
promtool check config /etc/prometheus/prometheus.yml
amtool check-config /etc/prometheus/alertmanager.yml
```

### Endpoints web de comprobación
- Servicio web monitorizado: `http://10.4.100.20` (esperado `200 OK`)
- Prometheus Targets: `http://10.4.100.10:9090/classic/targets` (esperado `4/4 UP`)
- Prometheus Alerts: `http://10.4.100.10:9090/classic/alerts` (esperado `10` reglas cargadas)
- Dashboard Grafana: `http://10.4.100.10:3000`

### Prueba controlada de alertas (`FIRING` / `RESOLVED`)
```bash
# En SRV-WEB-PROD: provoca alerta NginxCaido y aviso FIRING en Telegram (~20-30 s)
systemctl stop nginx

# Restauración del servicio y aviso RESOLVED en Telegram
systemctl start nginx
```

---

## 7. Seguridad y gestión de secretos

Por buenas prácticas de seguridad, ningún fichero con contraseñas, tokens o claves reales se incluye en el control de versiones:
- Los archivos reales `/etc/prometheus/alertmanager.yml` y `/etc/.mysqld_exporter.cnf` permanecen exclusivamente en los contenedores con permisos `640`.
- El repositorio publica únicamente las plantillas `.example` y declara los patrones sensibles en `.gitignore`.

---

## 8. Seguimiento del proyecto

- **Tablero Kanban (GitHub Projects):** https://github.com/users/jsandra610/projects/1/views/1
- **Estado actual:** Sprint 3 completado (Core MVP de observabilidad, dashboard y alertas en Telegram operativos).
- **Siguiente fase (Sprint 4):** Automatización de copias externas 3-2-1 (`vzdump` + `mysqldump` + Restic), pruebas de estrés/seguridad QA y simulacros cronometrados de RTO/RPO.
