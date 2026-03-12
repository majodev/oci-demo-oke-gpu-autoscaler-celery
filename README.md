# OKE On-Demand GPU with Celery + Cluster Autoscaler

This repository demonstrates an end-to-end pattern for **on-demand GPU execution** on OKE:

- Celery runs locally and submits Kubernetes jobs.
- Jobs request GPU (`nvidia.com/gpu: 1`) and target a tainted/labeled GPU node pool.
- OKE Cluster Autoscaler (add-on mode) scales the GPU node pool from **0 -> 1** when work arrives.
- After jobs finish and nodes stay unneeded, autoscaler scales GPU nodes back to **0**.

## Goal

Run bursty GPU workloads without keeping expensive GPU nodes online all the time.

## High-level Architecture

1. **OKE Enhanced Cluster** with 2 node pools:
- `system` pool (fixed size 1): hosts critical add-ons, including Cluster Autoscaler.
- `gpu` pool (`VM.GPU.A10.1`, min 0, max 1): used only for GPU jobs.

2. **Cluster Autoscaler add-on** (not standalone):
- Auth: workload identity (`kube-system/cluster-autoscaler`).
- Auto-discovery: node pools tagged `cluster_autoscaler=enabled`.
- Tuned for fast teardown:
  - `scaleDownDelayAfterAdd=3m`
  - `scaleDownUnneededTime=3m`

3. **Celery local app** (`app/`):
- Sends Kubernetes `Job` objects to the cluster.
- Job requests one GPU and runs `nvidia-smi` to prove GPU access.

## What gets provisioned by Terraform

- VCN, subnets, route table, internet gateway.
- Dedicated control-plane and worker NSGs (includes bootstrap/API traffic like 12250/6443/10250).
- OKE cluster (`ENHANCED_CLUSTER`) with public API endpoint.
- System node pool (1 node, OL8 image).
- GPU node pool (OL8 image, starts at 0).
- Cluster Autoscaler add-on configuration.
- IAM policy for workload identity access to node pool/compute/network actions.

Main infra files:
- `providers.tf`
- `variables.tf`
- `main.tf`
- `outputs.tf`
- `terraform.tfvars.example`

## Flow during a GPU task

1. Celery enqueues a task.
2. Celery task creates a Kubernetes Job with GPU request.
3. Job is initially `Pending` (no GPU node yet).
4. Autoscaler detects unschedulable pod and scales GPU pool up.
5. Job starts on new GPU node and prints NVIDIA driver/GPU info.
6. Job finishes.
7. Autoscaler scales GPU node pool down after unneeded timers.

## Deploy infra

```bash
cp terraform.tfvars.example terraform.tfvars
# edit values
terraform init
terraform plan
terraform apply
```

Then fetch kubeconfig via `kubeconfig_command` output.

## Celery demo app

Use the local app in `app/`:
- setup/run instructions: `app/README.md`
- runs Celery locally with Redis
- submits GPU Kubernetes Jobs via Python Kubernetes client

## Optional direct Kubernetes test

A direct pod test is also included:
- `k8s/gpu-driver-check-pod.yaml`

Useful for validating autoscaler behavior without Celery.

## Important caveats

- Ensure regional quota/capacity for `VM.GPU.A10.1`.
- Ensure NVIDIA device plugin/driver path is available on GPU nodes.
- Keep at least one non-autoscaled system node pool (required).
- If teardown is too aggressive, increase autoscaler scale-down timers.
- Restrict `k8s_api_allowed_cidr` for safer API endpoint exposure.
