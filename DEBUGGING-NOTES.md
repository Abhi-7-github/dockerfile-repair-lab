# Dockerfile Repair Lab - Debugging Notes & Evidence

## Executive Summary
This document records the diagnosis, step-by-step repairs, optimizations, and empirical runtime verification for the containerized Node.js application (`dockerfile-repair-lab`).

---

## 1. Initial Failure Reproduction

Running the initial build command:
```bash
docker build -t app:broken .
```

### Initial Build Output & Failure Log:
```text
#0 building with "desktop-linux" instance using docker driver
#1 [internal] load build definition from Dockerfile
#1 transferring dockerfile: 375B 0.0s done
#2 [auth] library/node:pull token for registry-1.docker.io
#3 [internal] load metadata for docker.io/library/node:notfound
#3 ERROR: docker.io/library/node:notfound: not found
------
 > [internal] load metadata for docker.io/library/node:notfound:
------
Dockerfile:1
--------------------
   1 | >>> FROM node:notfound
--------------------
ERROR: failed to build: failed to solve: node:notfound: failed to resolve source metadata for docker.io/library/node:notfound: docker.io/library/node:notfound: not found
```

---

## 2. Diagnosis & Repair Matrix (Five Break Families)

| # | Break Family | Broken Instruction / File State | Diagnosed Root Cause | Repair Action Taken |
|---|---|---|---|---|
| 1 | **Base Image** | `FROM node:notfound` (Line 1) | The image tag `node:notfound` does not exist on Docker Hub. | Replaced with official lightweight image `FROM node:18-alpine`. |
| 2 | **WORKDIR & Paths** | `COPY . .`<br>`WORKDIR /wrong` (Lines 4–5) | Files were copied into the container root (`/`) before setting `WORKDIR`. Setting `WORKDIR /wrong` afterwards caused paths to mismatch and invalidated layer caching on any code change. | Moved `WORKDIR /usr/src/app` to top. Re-ordered operations to copy `package*.json` first before installing dependencies. |
| 3 | **Dependency Installation** | `RUN npm install package-lock.json` (Line 8) | Syntax error: `npm install package-lock.json` attempts to fetch a non-existent package named `package-lock.json` from the npm registry. | Replaced with `RUN npm ci --only=production` for deterministic production dependency installation. |
| 4 | **Build Context & Exclusions** | `COPY missing-folder ./missing-folder` (Line 11)<br>`src` listed in `.dockerignore` | `missing-folder` did not exist in the build context. Concurrently, `.dockerignore` ignored the `src` directory, which caused runtime `Cannot find module './src/routes'` failures. | Removed the invalid `COPY missing-folder` line from `Dockerfile`. Removed `src` from `.dockerignore` while keeping standard exclusions (`node_modules`, `.git`, `.env`). |
| 5 | **Startup Command** | `CMD ["npm", "run", "production"]` (Line 16) | `package.json` contains `"start": "node app.js"`, but no `production` script. Container crashed immediately upon start with `missing script: production`. | Changed to `CMD ["npm", "start"]`. |

---

## 3. Repaired Files

### `Dockerfile`
```dockerfile
# Use lightweight Node.js 18 Alpine base image
FROM node:18-alpine

# Set working directory inside container
WORKDIR /usr/src/app

# Copy package dependency definitions first for optimal layer caching
COPY package*.json ./

# Install production dependencies cleanly using npm ci
RUN npm ci --only=production

# Copy remaining application source files
COPY . .

# Expose port application listens on
EXPOSE 8080

# Specify container startup command
CMD ["npm", "start"]
```

### `.dockerignore`
```text
node_modules
.git
.gitignore
Dockerfile
DEBUGGING-NOTES.md
.env
npm-debug.log
```

---

## 4. Build Optimization Strategy

1. **Base Image Efficiency**: Using `node:18-alpine` reduces image size significantly compared to full `node:18` or `ubuntu` base images.
2. **Layer Caching**: Separating `COPY package*.json ./` and `RUN npm ci --only=production` from `COPY . .` ensures that changing source code does not trigger expensive dependency re-installation.
3. **Context Trimming**: Updated `.dockerignore` prevents unnecessary host files (`node_modules`, `.git`, documentation) from inflating build context transfer sizes while retaining necessary application code (`src/`).

---

## 5. Verification & Evidence

### Step A: Clean Image Build
Command:
```bash
docker build -t app:fixed .
```

Build Result Log:
```text
#1 [internal] load build definition from Dockerfile
#2 [internal] load metadata for docker.io/library/node:18-alpine
#6 [2/5] WORKDIR /usr/src/app
#7 [3/5] COPY package*.json ./
#8 [4/5] RUN npm ci --only=production
#8 2.483 added 68 packages, and audited 69 packages in 2s
#9 [5/5] COPY . .
#10 naming to docker.io/library/app:fixed done
Successfully built and tagged app:fixed
```

### Step B: Running Container Execution
Command:
```bash
docker run -d -p 8080:8080 --name app-repaired app:fixed
```

Container Log (`docker logs app-repaired`):
```text
> dockerfile-repair-lab@1.0.0 start
> node app.js

Server is running on port 8080
```

### Step C: Endpoint HTTP GET Verification
Command:
```bash
curl -i http://localhost:8080
```

HTTP Response:
```http
HTTP/1.1 200 OK
X-Powered-By: Express
Content-Type: text/html; charset=UTF-8
Content-Length: 1949

<!DOCTYPE html>
<html lang="en">
<head>
    <title>Docker Repair Lab</title>
    ...
</head>
<body>
    <div class="container">
        <h1>Docker Repair Lab Running Successfully</h1>
        <p>If you can see this page, it means you have successfully repaired the Dockerfile...</p>
        <div class="badge">Success</div>
    </div>
</body>
</html>
```
