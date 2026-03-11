This is the terraform provider codebase for interacting with OCI. It has multiple examples under `../examples`.

I want to do a demo for a customer call. This demo must involve:
* an OKE cluster with the horizontal cluster autoscaler installed and a very minimal nodepool just for houseing the scaler
* the autoscaler should control an additional nodepool with VM with the VM.GPU.A10 shape, a single node that is only spawned on-demand if the autoscaler sees a pod requesting a GPU

Please provide the terraform code to provision this base setup (in the subfolder demo).
If you have any questions, feel free to reach out.

Please find further docs in this demo subfolder.