I want to do a demo for a customer call. This demo must involve:
* an OKE cluster with the horizontal cluster autoscaler installed and a very minimal nodepool just for houseing the scaler
* the autoscaler should control an additional nodepool with VM with the VM.GPU.A10 shape, a single node that is only spawned on-demand if the autoscaler sees a pod requesting a GPU

Please provide the terraform code to provision this base setup (in this workspace).

For your reference:
* there is the OCI terraform provider codebase for interacting with OCI available under `terraform-provider-oci`. It has very good examples under `terraform-provider-oci/examples`.
* Furthermore the `technology-engineering` repo is available as well and provides best practise setups e.g. for OKE, use it as well.
* `clusterautoscaler_github.md` and `clusterautoscaler_oci_docs.md` are the official docs for cluster autoscaler.
* I want to include a celery into the demo *later* after that OKE infrastructure is actually provisioned (a "job" that has GPU workloads spawns an on-demand k8s node and executes it)

If you have any questions, feel free to reach out.