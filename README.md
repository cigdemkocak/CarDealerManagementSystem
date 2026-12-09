   # Car Dealer Management System
   [![Car Dealer CI](https://github.com/cigdemkocak/CarDealerManagementSystem/actions/workflows/carDealerCi.yml/badge.svg)](https://github.com/cigdemkocak/CarDealerManagementSystem/actions/workflows/carDealerCi.yml)
   
A RESTful API built with Spring Boot for managing car dealer operations including user authentication, car sales, and real-time currency conversion.

---

## 🛠️ Technologies Used

**Backend**
- Java 17, Spring Boot 3.5.13
- Spring Security 6 with JWT (jjwt 0.11.5)
- Spring Data JPA, Bean Validation, Lombok

**Database**
- PostgreSQL 15

**DevOps & Cloud**
- Docker & Docker Compose
- GitHub Actions (CI: build + all tests; CD: automated deploy to EC2 with health check and automatic rollback)
- AWS EC2 (Amazon Linux 2023) with an Elastic IP

**Testing**
- JUnit 5, Mockito, `@WebMvcTest`
- Testcontainers (integration tests against a real PostgreSQL container)

**API Documentation & Tools**
- Swagger / OpenAPI (springdoc-openapi)
- Postman

---

## ⚙️ Architecture & Features

- **CI/CD Pipeline** — Every push to `main` builds the project and runs all tests (including Testcontainers integration tests). If they pass, the exact tested commit is deployed to EC2 automatically. Pull requests only run the CI part.
- **Exception Architecture** — Global exception handling with custom error messages
- **JWT Security** — `JWTService` for token generation/validation, `JWTAuthenticationFilter` for request filtering, `AuthEntryPoint` for unauthorized access handling, stateless sessions
- **Authentication** — Register, login and refresh token flows; passwords hashed with BCrypt, refresh tokens stored server-side
- **Duplicate Prevention** — Usernames are unique (enforced at service and database level)
- **Currency Integration** — Real-time exchange rate fetching from the Central Bank of Turkey (TCMB)
- **Car Sales** — Full car purchase flow with USD currency conversion
- **Testing** — Web-layer tests with JUnit 5 and Mockito, plus end-to-end integration tests with Testcontainers
- **API Documentation** — Interactive Swagger UI with built-in JWT "Authorize" support
- **Deployment** — Containerized with Docker Compose and deployed on AWS EC2 with a health check and automatic rollback

---
## 🧪 Testing

The project has two kinds of tests.

### Web-layer tests

Controller tests using JUnit 5 and Mockito, isolating controller logic from the service and persistence layers with `@WebMvcTest`.

Coverage includes:

- ✅ Successful customer creation with valid data
- ✅ Input validation failures (400 Bad Request) for missing/empty required fields (firstName, lastName, tckn)
- ✅ Input validation failures for null foreign key references (addressId, accountId)
- ✅ Verification that the service layer is never invoked when validation fails

### Integration tests (Testcontainers)

End-to-end tests start the full Spring Boot application on a random port and run it against a real, disposable **PostgreSQL 15** container. No mocks are used for the web, security, service or persistence layers, so the tests exercise the real HTTP → JWT security → controller → service → repository → database chain. The only mocked component is the external TCMB currency rates service, which keeps the tests independent of the internet and of the daily exchange rate.

**Happy path (ordered flow):**

1. PostgreSQL container is created and running
2. User registers
3. User authenticates and receives a JWT token
4. Address is saved
5. Account is saved
6. Customer is saved
7. Car dealer is saved (with its own address)
8. Car is saved
9. Car is assigned to the dealer
10. Car is bought (car status changes to `SALED`)

**Negative cases:**

- ✅ Saving a customer without a JWT token is rejected
- ✅ Saving a second car dealer with an already used address is rejected
- ✅ Selling an already sold car is rejected

Each response is checked field by field against the request (e.g. names, IBAN, amounts, related entity ids).

**Requirements:** Docker must be running, because Testcontainers starts the PostgreSQL container automatically. The tests do not use the database from `docker-compose.yml` or your local PostgreSQL.

### Test tooling

- JUnit 5
- Mockito (`@MockitoBean`)
- Spring Boot Test (`@WebMvcTest`, `@SpringBootTest`)
- Testcontainers (PostgreSQL) with `@ServiceConnection`
- Bean Validation (`@NotBlank`, `@NotNull`)

### Running the tests

```bash
mvn test
```

Tests are also automatically executed on every push via the CI pipeline (GitHub Actions).

## 📖 API Documentation (Swagger)

Once the application is running, the interactive API documentation is available at:

- **Swagger UI:** http://localhost:8080/swagger-ui/index.html
- **OpenAPI JSON:** http://localhost:8080/v3/api-docs
  
![Swagger UI](docs/swagger-ui.png)
![API Endpoints](docs/api-endpoints.PNG)

### How to try the API with Swagger

1. Open Swagger UI in your browser
2. Create a user with `POST /register`
3. Log in with `POST /authenticate` and copy the `accessToken` value from the `payload` object in the response
4. Click the **Authorize** button (top right) and paste the token (without the `Bearer` prefix)
5. Now you can call any protected endpoint directly from the UI

## 🌐 Live Demo

- **Swagger UI:** http://16.16.235.224:8080/swagger-ui/index.html

> **Note:** The demo runs on a personal AWS learning account and may be offline at times. It is served over plain HTTP (no TLS), so please **do not enter real passwords or personal data**. Use throwaway credentials when registering a test user. Feel free to contact me for a live walkthrough.

## ☁️ Deployment (AWS EC2)

The application runs on a single AWS EC2 instance (Amazon Linux 2023) with Docker Compose running the Spring Boot app and PostgreSQL.

### CI/CD flow

```mermaid
flowchart LR
    A[Push to main] --> B[Build and Test<br/>mvn verify + Testcontainers]
    B -->|tests pass| C[Deploy job<br/>SSH to EC2]
    B -->|tests fail| X[Stop: nothing is deployed]
    C --> D[git reset to tested commit<br/>docker compose up -d --build]
    D --> E{Health check<br/>within 150s}
    E -->|healthy| F[Deploy succeeded]
    E -->|unhealthy| G[Roll back to previous commit]
    G --> H[Job fails, previous version keeps running]
```

- The deploy job runs only on pushes to `main` and only after the test job succeeds (`needs: build`). Pull requests, including forks, never reach the deploy step or the secrets.
- The exact commit SHA that passed CI is deployed. Concurrent deploys are queued, not run in parallel.
- After the containers are rebuilt, the server checks that the app answers over HTTP. If it does not, the previous commit is rebuilt automatically and the job is marked as failed.
- The rollback was verified by pushing a deliberately broken datasource configuration: tests stayed green, the deploy failed the health check, and the previous version was restored automatically.
- The database container and its volume are never recreated by a deploy. Note that rollback restores code only, not database schema changes.
- The deploy logic lives in [`scripts/deploy.sh`](scripts/deploy.sh) (health check and rollback).

### Security notes

- Secrets (database password, JWT secret) are injected through a `.env` file on the server that is excluded from Git
- GitHub Actions uses a dedicated, passwordless deploy key (separate from my admin key), stored as a GitHub secret
- The server host key is pinned (`StrictHostKeyChecking=yes` with a stored `known_hosts` entry)
- SSH is key-only (password authentication is disabled). Port 22 is open to the internet because GitHub-hosted runner IPs are not fixed
- PostgreSQL is not exposed to the internet, it is only reachable inside the Docker network
- The application container runs as a non-root user
- The instance has an Elastic IP, so the address survives stop/start

## 📌 API Endpoints

### 🔓 Authentication (Public)
| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/register` | Register a new user |
| POST | `/authenticate` | Login and receive JWT token |
| POST | `/refreshToken` | Refresh an existing JWT token |

### 🔐 Protected Endpoints (Requires JWT)

#### Address
| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/rest/api/address/save` | Save a new address |

#### Account
| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/rest/api/account/save` | Save a new account |

#### Customer
| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/rest/api/customer/save` | Save a new customer |

#### Car Dealer
| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/rest/api/carDealer/save` | Save a new car dealer |

#### Car
| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/rest/api/car/save` | Save a new car |

#### Dealer Car
| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/rest/api/dealerCar/save` | Assign a car to a dealer |

#### Currency Rates
| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/rest/api/currency-rates?startDate=DD-MM-YYYY&endDate=DD-MM-YYYY` | Fetch exchange rates from TCMB |

#### Car Sales
| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | `/rest/api/saled-car/save` | Process a car sale |

---

## 🔒 Security Flow

1. User registers via `/register`
2. User logs in via `/authenticate` and receives a **JWT token**
3. JWT token is included in the `Authorization: Bearer <token>` header for protected requests
4. Token can be renewed via `/refreshToken`

---

## 🗄️ Database

- **PostgreSQL** is used as the relational database
- Entities: `User`, `Address`, `Account`, `Customer`, `CarDealer`, `Car`, `DealerCar`, `SaledCar`

---

## 🚀 Getting Started

### Option 1: Running with Docker (Recommended)

Make sure you have [Docker](https://www.docker.com/) and Docker Compose installed on your machine.

1. Clone the repository:

   ```bash
   git clone https://github.com/cigdemkocak/CarDealerManagementSystem.git
   cd CarDealerManagementSystem
   ```

2. Create your environment file from the example and set your own values:

   ```bash
   cp .env.example .env
   ```

   Then edit `.env` and set a strong `POSTGRES_PASSWORD` and a `JWT_SECRET`. You can generate a secret with:

   ```bash
   openssl rand -base64 48
   ```

   > The `.env` file contains secrets and is excluded from Git. Never commit it.

3. Build and run the application using Docker Compose:

   ```bash
   docker compose up -d --build
   ```

4. The application will be up and running at http://localhost:8080 (Swagger UI: http://localhost:8080/swagger-ui/index.html). PostgreSQL is only reachable inside the Docker network and is not exposed on the host.

5. To stop the containers:

   ```bash
   docker compose down
   ```
### Option 2: Running Locally (Manual)

####  Prerequisites
- Java 17+
- PostgreSQL
- Maven

####  Installation

1. Clone the repository (same as above).
2. Create a PostgreSQL database and set the connection details as environment variables:

   ```bash
   export DB_URL=jdbc:postgresql://localhost:5432/your_db
   export DB_USERNAME=your_username
   export DB_PASSWORD=your_password
   ```

   On Windows (PowerShell) use `$env:DB_URL="..."` instead of `export`.
3. Run the application:

   ```bash
   mvn spring-boot:run
   ```

4. Open Swagger UI at http://localhost:8080/swagger-ui/index.html or test with Postman.

