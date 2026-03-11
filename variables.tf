variable "tenancy_ocid" {
  description = "OCID of the OCI tenancy"
  type        = string
}

variable "user_ocid" {
  description = "OCID of the OCI user"
  type        = string
}

variable "fingerprint" {
  description = "API key fingerprint"
  type        = string
}

variable "private_key_path" {
  description = "Path to the OCI API private key"
  type        = string
}

variable "region" {
  description = "OCI region where OKE and network resources are created"
  type        = string
}

variable "home_region" {
  description = "Tenancy home region for IAM policy creation"
  type        = string
}

variable "compartment_ocid" {
  description = "Compartment OCID for OKE and network resources"
  type        = string
}

variable "cluster_name" {
  description = "OKE cluster name"
  type        = string
  default     = "oke-ca-gpu-demo"
}

variable "kubernetes_version" {
  description = "Pinned Kubernetes version (optional). If null, the latest available cluster option is used."
  type        = string
  default     = null
}

variable "ssh_public_key" {
  description = "SSH public key for worker nodes"
  type        = string
}

variable "create_autoscaler_policy" {
  description = "Create IAM policy for autoscaler workload identity"
  type        = bool
  default     = true
}

variable "vcn_cidr" {
  description = "CIDR block for demo VCN"
  type        = string
  default     = "10.42.0.0/16"
}

variable "endpoint_subnet_cidr" {
  description = "CIDR for OKE control plane endpoint subnet"
  type        = string
  default     = "10.42.0.0/24"
}

variable "lb_subnet_cidr" {
  description = "CIDR for OKE service load balancer subnet"
  type        = string
  default     = "10.42.1.0/24"
}

variable "node_subnet_cidr" {
  description = "CIDR for OKE node subnet"
  type        = string
  default     = "10.42.2.0/24"
}

variable "k8s_api_allowed_cidr" {
  description = "CIDR allowed to access the public Kubernetes API endpoint"
  type        = string
  default     = "0.0.0.0/0"
}

variable "system_node_shape" {
  description = "Shape for the non-autoscaled system node pool"
  type        = string
  default     = "VM.Standard.E5.Flex"
}

variable "system_node_ocpus" {
  description = "OCPUs per system node"
  type        = number
  default     = 1
}

variable "system_node_memory_gb" {
  description = "Memory (GB) per system node"
  type        = number
  default     = 16
}

variable "gpu_node_shape" {
  description = "GPU shape used for the autoscaled workload pool"
  type        = string
  default     = "VM.GPU.A10.1"
}

variable "gpu_pool_min_size" {
  description = "Minimum autoscaled size for GPU node pool"
  type        = number
  default     = 0
}

variable "gpu_pool_max_size" {
  description = "Maximum autoscaled size for GPU node pool"
  type        = number
  default     = 1
}

variable "autoscaler_replicas" {
  description = "Cluster Autoscaler add-on replicas"
  type        = number
  default     = 2
}

variable "autoscaler_max_node_provision_time" {
  description = "Maximum time Cluster Autoscaler waits for a new node to become ready"
  type        = string
  default     = "25m"
}

variable "autoscaler_scale_down_delay_after_add" {
  description = "How long after scale-up before considering a node for scale-down"
  type        = string
  default     = "3m"
}

variable "autoscaler_scale_down_unneeded_time" {
  description = "How long a node must stay unneeded before scale-down"
  type        = string
  default     = "3m"
}
