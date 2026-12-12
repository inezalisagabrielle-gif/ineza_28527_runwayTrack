# Kigali Smart Airport — Runway Slot Scheduling and Conflict Prevention System

**Student Name:** INEZA Lisa Gabrielle  
**Student ID:** 28527  
**Course:** INSY 8311 · Database Development with PL/SQL  
**Instructor:** Eric Maniraguha  
**Institution:** Adventist University of Central Africa (AUCA)  

---

## 1. Project Title
**Kigali Smart Airport — Runway Slot Scheduling and Conflict Prevention System**

---

## 2. Problem Statement
Small and mid-sized international airports such as Kigali International Airport operate under high-density constraints, where multiple aircraft arrival and departure requests frequently cluster around peak traffic hours. Managing runway slots and gate allocations across disconnected spreadsheets or manual logs leads to scheduling conflicts, buffer time violations, and increased fuel burn due to unnecessary low-altitude holding patterns. Manual record-keeping also lacks automated validation for mandatory wake-turbulence separation intervals between different aircraft types (e.g., Heavy vs. Medium jets).

---

## 3. Objectives
- **Main Objective:** Develop a centralized Oracle PL/SQL database system that automates runway slot allocations and prevents double-booking conflicts in real time.
- **Specific Objectives:**
  1. Design a normalized 3NF schema to store runway availability, aircraft wake-turbulence classifications, master flight schedules, slot requests, and system audit logs.
  2. Implement PL/SQL database triggers and package procedures to enforce mandatory wake-turbulence separation buffers and block overlapping slot allocations.
  3. Build an interactive Streamlit (or APEX) user interface connected live to the Oracle database to allow air traffic controllers to manage slots and view conflict alerts.

---

## 4. Data Source
- **Dataset:** [Kaggle US Flights & Airport Operations Dataset 2024](https://www.kaggle.com/datasets/olegbogomolov/us-flights-dataset-2024-raw-data) / [Airport Operations Multi-Table Dataset](https://www.kaggle.com/datasets/sinanshereef/airport-operations-multi-table-dataset).
- **Description:** Contains flight numbers, ICAO aircraft model codes, origin/destination hubs, scheduled and actual departure/arrival timestamps, assigned gate IDs, and runway slot allocations.

---

## 5. Innovation Layer
**User Interface (Oracle APEX):**
An interactive web-based application built using Oracle Application Express (APEX) connected live to the Oracle database. Air traffic controllers use the APEX interface to submit slot requests, manage flight schedules, and instantly view live runway slot assignments alongside automated conflict alerts.

---

## 6. Phase I – Business Process Modeling

### Process: Runway Slot Request and Allocation
This process gives each arriving or departing flight a safe runway time (slot) and a gate at Kigali International Airport. It prevents two aircraft from using the same runway minute or the same gate, and it enforces the wake-turbulence separation between aircraft. Each request ends as approved, with a slot and a gate, or as rejected, with a written reason.

### Actors
| Actor (swimlane) | Responsibility |
|---|---|
| **Airline Operations Officer** | Checks the flight schedule, submits slot requests, and resubmits or withdraws a rejected request |
| **Runway Management System (Oracle PL/SQL)** | Checks runway status, double booking and wake separation, then allocates or rejects the request and logs the result |
| **Air Traffic Controller** | Reviews flagged requests, decides on manual overrides and assigns gates |
| **Airport Operations Manager** | Maintains runways, gates and separation rules, and monitors the timeline and audit log |

### Main steps
1. The airline checks that the flight is registered and active, and registers or updates it if needed.
2. The airline submits a slot request.
3. The system checks the runway status and aircraft size, then double booking, then wake separation.
4. If separation is not sufficient, the controller reviews the request and approves or refuses an override.
5. The system allocates the slot, or rejects the request with a reason. A rejected airline can try another time or withdraw.
6. The controller selects a free gate that fits the aircraft and saves the assignment.
7. The airline receives the slot and gate confirmation, and the manager monitors the result.

### Data activities (CRUD)
| Operation | Where it happens |
|---|---|
| **Create** | Slot requests, runway slots, gate assignments, audit log entries |
| **Retrieve** | Flight schedules, runways, aircraft types, separation rules, existing slots and gates |
| **Update** | Flight details, request status (approved or rejected), runway, gate and rule settings |
| **Delete** | Withdrawn requests. This is a logical delete: the status becomes `CANCELLED`, so the history is kept |

### Deliverables
- **Editable diagram (draw.io):** [View the BPMN diagram](https://viewer.diagrams.net/?tags=%7B%7D&lightbox=1&viewer-ui=classic&highlight=0000ff&edit=_blank&layers=1&nav=1&title=runway_slot_bpmn.drawio&dark=auto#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)
- **Diagram (PDF):** [business_process_diagram.pdf](docs/business_process/business_process_diagram.pdf)
- **Explanation (PDF):** [business_process_explanation.pdf](docs/business_process/business_process_explanation.pdf)

---

## 7. Planned Database Tables & PL/SQL Features

### Database Schema (3NF)
| Table | Purpose |
|---|---|
| `AIRLINES` | Airlines operating at the airport |
| `AIRCRAFT_TYPES` | Aircraft models with wake category (Heavy/Medium/Light) and size category |
| `AIRPORTS_RUNWAYS` | Runway dimensions, operational status and size limits |
| `GATES` | Gates, their size limits and status |
| `SYSTEM_USERS` | Users and their roles |
| `FLIGHT_SCHEDULES` | Master registry of arrivals and departures |
| `WAKE_SEPARATION_RULES` | Minimum minutes between leading and following aircraft |
| `SLOT_REQUESTS` | Slot requests and their status |
| `RUNWAY_SLOTS` | Assigned runway times |
| `GATE_ASSIGNMENTS` | Gate bookings per flight |
| `SLOT_AUDIT_LOGS` | Audit trail of approvals, rejections, overrides and blocked conflicts |

### Planned PL/SQL Features
- **Package (`pkg_runway_mgmt`):** Encapsulates core procedures, including `submit_request`, `assign_slot`, `reconcile_flight_delays`, `cancel_slot` and `assign_gate`.
- **Functions:** `fn_check_slot_conflict` (returns BOOLEAN), `fn_calculate_wake_buffer` (returns separation minutes).
- **Triggers on `RUNWAY_SLOTS`:** `trg_prevent_double_booking`, `trg_enforce_wake_separation`, `trg_audit_slot_changes`.
- **Cursors & Exceptions:** Explicit cursors for batch slot allocation; custom exceptions (`e_slot_conflict`, `e_insufficient_separation`).

---

## 8. Folder Structure
```text
.
├── README.md
├── data/
│   └── raw_flights_dataset.csv
├── docs/
│   ├── proposal/
│   │   └── Phase0_Proposal_Ineza_28527.pdf
│   ├── research/
│   │   └── research_log.md
│   ├── presentation/
│   │   └── Phase0_Presentation_Ineza_28527.pptx
│   └── business_process/
│       ├── business_process_diagram.drawio
│       ├── business_process_diagram.pdf
│       └── business_process_explanation.pdf
└── sql/
    ├── 01_schema.sql
    ├── 02_plsql_packages.sql
    └── 03_test_scenarios.sql
```
