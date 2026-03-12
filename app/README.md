# Local Celery -> Kubernetes GPU Job Demo

This demo runs Celery locally and submits GPU jobs into your OKE cluster.

## What it does
- Celery worker runs on your local machine.
- A Celery task calls Kubernetes API using your local kubeconfig.
- The task creates a Kubernetes `Job` that requests `nvidia.com/gpu: 1`.
- Job targets your GPU node pool using:
  - `nodeSelector: workload=gpu`
  - toleration for `nvidia.com/gpu-only=true:NoSchedule`

## Prerequisites
- `uv` installed
- Access to your OKE cluster (`kubectl get nodes` works)
- Redis locally (provided via `docker-compose.yml`)

## Setup
```bash
cd app
uv sync
cp .env.example .env
```

## Start Redis
```bash
docker compose up -d redis
```

## Start Celery Worker
```bash
cd app
uv run --env-file .env celery -A demo_app.celery_app:celery_app worker -l info
```

## Queue a GPU Job
In another terminal:
```bash
cd app
uv run --env-file .env python submit_job.py --namespace default --hold-seconds 120
```

This prints a Celery task id.

## Get Celery Result
```bash
cd app
uv run --env-file .env python get_result.py <task-id>
```

## Observe Kubernetes Job
```bash
kubectl get jobs,pods -n default -l app=celery-gpu-demo -w
kubectl logs -n default job/<job-name>
```

## Notes
- Job has `activeDeadlineSeconds=600` by default.
- Job object is auto-cleaned using `ttlSecondsAfterFinished=300` by default.
- Override image via `GPU_JOB_IMAGE` in `.env` if needed.
