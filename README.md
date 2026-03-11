# OKE Cluster Autoscaler GPU Demo (Terraform)

This Terraform stack provisions:
- An **Enhanced OKE** cluster
- A minimal **system** node pool (1 node) to host autoscaler system pods
- A second node pool on **VM.GPU.A10.1** initialized at **0 nodes**
- The OKE **ClusterAutoscaler** add-on configured to discover tagged node pools
- IAM workload-identity policy for the `kube-system/cluster-autoscaler` service account

The GPU node pool is tagged with `cluster_autoscaler=enabled` and autoscaler bounds (`minSize`, `maxSize`).

Cluster Autoscaler is configured as the **OKE add-on** (not standalone), with:
- `authType=workload`
- `numOfReplicas=2`
- `maxNodeProvisionTime=25m`
- `scaleDownDelayAfterAdd=3m`
- `scaleDownUnneededTime=3m`

Worker node images are selected automatically as the **latest Oracle Linux 8** images compatible with each node shape.

## Files
- `providers.tf`: provider setup and home-region alias
- `variables.tf`: inputs and defaults
- `main.tf`: network, cluster, node pools, add-on, IAM policy
- `outputs.tf`: key output values
- `terraform.tfvars.example`: example values

## Usage

```bash
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars
terraform init
terraform plan
terraform apply
```

After apply, use the output `kubeconfig_command` to fetch kubeconfig.

## Demo trigger (GPU pod)
An example manifest is included at `k8s/gpu-driver-check-pod.yaml`.
The CUDA test image is pinned by digest (amd64) and uses a fully-qualified name (`docker.io/...`) to avoid short-name ambiguity on hardened runtimes.

```bash
kubectl apply -f k8s/gpu-driver-check-pod.yaml
kubectl get pod gpu-driver-check -w
kubectl logs gpu-driver-check
```

What you should see:
- The pod starts as `Pending` first (no GPU nodes yet).
- Cluster Autoscaler scales the GPU node pool from 0 to 1.
- Pod logs include `nvidia-smi` output (driver version, GPU model, UUID).
- Pod runtime is capped at 10 minutes (`activeDeadlineSeconds: 600`).

The manifest requests exactly one GPU (`nvidia.com/gpu: 1`), which gives exclusive allocation of one GPU device to the container.
Scheduling is based on both `nodeSelector` and resource requests: the autoscaler reacts to an unschedulable pod, and only the GPU pool can satisfy `workload=gpu` plus `nvidia.com/gpu: 1`.

After the pod terminates, the GPU node is eligible for removal after roughly `3m + 3m` (delay-after-add + unneeded-time), plus normal autoscaler reconciliation/deletion time.

## GPU taint setup (auto)
The GPU pool is auto-tainted at node bootstrap using custom cloud-init that re-runs `oke_init.sh` with:
- `--register-with-taints=nvidia.com/gpu-only=true:NoSchedule`

The `workload=gpu` label is set by OKE node pool `initial_node_labels` in Terraform.

So every newly scaled GPU node starts with the taint already applied.  
The included demo pod has the matching toleration:
- `key: nvidia.com/gpu-only`
- `value: "true"`
- `effect: NoSchedule`

## Notes
- `gpu_node_shape` defaults to `VM.GPU.A10.1`.
- For IAM policy creation, set `home_region` to your tenancy home region.
- The stack assumes public worker subnets for demo simplicity.
- Dedicated control-plane and worker NSGs are configured, including bootstrap/API ports (12250/6443). Restrict `k8s_api_allowed_cidr` from `0.0.0.0/0` to your client CIDR for safer access.
- If scale-down feels too aggressive for your jobs, increase `autoscaler_scale_down_delay_after_add` and `autoscaler_scale_down_unneeded_time`.
