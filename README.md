# Plataforma de Observabilidad Corporativa y Plan de Contingencia ante Desastres (DRP)

**Trabajo Fin de Ciclo (TFC) — CFGS en Administración de Sistemas Informáticos en Red (ASIR)**  
**Centro:** IES La Marisma (Huelva) · **Curso académico:** 2026–2027 · **Autor:** Jesús Santana Drago

![Proxmox VE](https://img.shields.io/badge/Proxmox%20VE-8.x-E57000?style=flat-square&logo=proxmox&logoColor=white)
![Prometheus](https://img.shields.io/badge/Prometheus-Observabilidad-E6522C?style=flat-square&logo=prometheus&logoColor=white)
![Grafana](https://img.shields.io/badge/Grafana-Dashboards-F46800?style=flat-square&logo=grafana&logoColor=white)
![Restic](https://img.shields.io/badge/DRP-vzdump%20%2B%20Restic%20AES--256-16A34A?style=flat-square)
![Licencia](https://img.shields.io/badge/Stack-100%25%20Open%20Source-2563EB?style=flat-square)

---

## Descripción del proyecto

Diseño e implantación de una plataforma de **monitorización proactiva** (Prometheus, Grafana y Alertmanager con avisos en tiempo real vía Telegram) integrada con un **Plan de Recuperación ante Desastres (DRP)** basado en copias externas cifradas (regla 3-2-1) sobre contenedores ligeros LXC en **Proxmox VE**.

El objetivo es sustituir la administración reactiva habitual en pymes por una solución de coste cero en licencias capaz de anticipar saturaciones de recursos, notificar incidencias en segundos y certificar tiempos reales de recuperación (**RTO**) y pérdida de datos (**RPO**) mediante simulacros cronometrados.

---

## Arquitectura e infraestructura base

La infraestructura se despliega en el nodo Proxmox VE `marisma001` sobre una LAN aislada con administración remota por túnel VPN y microsegmentación lógica mediante cortafuegos **UFW** (`default deny incoming`):

| Nodo / Contenedor | Tipo y SO | IP estática | Recursos | Servicios y función |
| :--- | :--- | :--- | :--- | :--- |
| **`marisma001`** | Host Proxmox VE 8.x | `10.242.0.150` (`:8006`) | Nodo físico del centro | Hipervisor LXC y respaldos `vzdump` hacia NAS |
| **`CT 545 (SRV-OBSERVABILITY)`** | LXC Debian 12 (sin privilegios) | `10.4.100.10/16` | 2 vCPU · 2 GB RAM · 20 GB SSD | Prometheus (`:9090`), Grafana (`:3000`), Alertmanager (`:9093`) |
| **`CT 546 (SRV-WEB-PROD)`** | LXC Ubuntu 24.04 LTS (sin privilegios) | `10.4.100.20/16` | 1 vCPU · 1 GB RAM · 10 GB disco | Nginx (`:80`), MariaDB (`127.0.0.1:3306`), `node_exporter` (`:9100`), `blackbox_exporter` (`:9115`), `mysqld_exporter` (`:9104`) |

> Los puertos de exportación de métricas (`9100`, `9115` y `9104`) permanecen filtrados por UFW para aceptar peticiones únicamente desde `10.4.100.10`.

![Arquitectura Lógica y Topología de Red](docs/arquitectura/03_arquitectura_red.png)

---

## Objetivos de continuidad y calidad (KPIs)

* **Detección proactiva (MTTD):** ≤ 45 segundos desde la superación del umbral hasta la notificación en Telegram (`FIRING` / `RESOLVED`).
* **Tiempo de recuperación (RTO objetivo):** < 15 minutos en los simulacros cronometrados de desastre.
* **Punto de recuperación (RPO objetivo):** < 60 minutos, auditado empíricamente mediante la tabla `AUDITORIA_RPO` en MariaDB (`db_observabilidad_drp`).
* **Respaldo 3-2-1:** Copias completas `.tar.zst` (`vzdump`) en el NAS local del centro + volcados lógicos cifrados con AES-256 (`mysqldump` + `Restic`) hacia almacenamiento externo compatible con S3.
* **Coste en licencias:** 0 € (stack íntegramente Open Source).

---

## Estructura del repositorio

```text
├── README.md
├── docs/
│   ├── memoria_v2.0.pdf                  # Memoria Incremental v2.0 (Capítulos 1 a 5)
│   └── arquitectura/
│       ├── 01_gantt.jpg                  # Cronograma oficial del TFC (4 Sprints)
│       ├── 02_wbs_edt.jpg                # Estructura de Desglose del Trabajo (WBS/EDT)
│       ├── 03_arquitectura_red.jpg       # Arquitectura lógica y topología L2/L3
│       ├── 04_secuencia_uml.jpg          # Diagrama de secuencia UML (detección y DRP)
│       ├── 05_esquema_er.png             # Modelo E/R de auditoría RPO (MariaDB)
│       ├── 06_wireframe_grafana.jpg      # Wireframe del dashboard corporativo
│       └── 07_flujo_kanban.png           # Protocolo de gestión de incidencias
├── config/                               # (Sprint 3) YAML de Prometheus, Alertmanager y dashboards JSON
└── scripts/                              # (Sprint 3-4) Scripts de UFW, auditoría RPO y backups Restic
