data "oci_identity_availability_domains" "ads" {
  compartment_id = var.tenancy_ocid
}

data "oci_containerengine_cluster_option" "cluster_options" {
  cluster_option_id = "all"
}

data "oci_containerengine_node_pool_option" "node_pool_options" {
  compartment_id      = var.compartment_ocid
  node_pool_option_id = "all"
}

data "oci_core_images" "system_shape_images" {
  compartment_id = var.tenancy_ocid
  shape          = var.system_node_shape
}

data "oci_core_images" "gpu_shape_images" {
  compartment_id = var.tenancy_ocid
  shape          = var.gpu_node_shape
}

locals {
  ad_name = data.oci_identity_availability_domains.ads.availability_domains[0].name

  kubernetes_version = coalesce(
    var.kubernetes_version,
    data.oci_containerengine_cluster_option.cluster_options.kubernetes_versions[0]
  )

  source_image_ids = [
    for source in data.oci_containerengine_node_pool_option.node_pool_options.sources : source.image_id
    if length(regexall("^Oracle-Linux-8", source.source_name)) > 0
  ]

  system_candidate_images = [
    for image in data.oci_core_images.system_shape_images.images : image
    if length(regexall("^Oracle-Linux-8", image.display_name)) > 0
    && contains(local.source_image_ids, image.id)
  ]

  gpu_candidate_images = [
    for image in data.oci_core_images.gpu_shape_images.images : image
    if length(regexall("^Oracle-Linux-8", image.display_name)) > 0
    && contains(local.source_image_ids, image.id)
  ]

  # RFC3339 timestamps are lexicographically sortable, so this picks newest OL8 image.
  system_pool_image_id = split(
    "|",
    reverse(sort([for image in local.system_candidate_images : "${image.time_created}|${image.id}"]))[0]
  )[1]

  # RFC3339 timestamps are lexicographically sortable, so this picks newest OL8 image.
  gpu_pool_image_id = split(
    "|",
    reverse(sort([for image in local.gpu_candidate_images : "${image.time_created}|${image.id}"]))[0]
  )[1]

  gpu_pool_user_data = base64encode(<<-EOT
    #!/bin/bash
    set -euxo pipefail
    curl --fail -H "Authorization: Bearer Oracle" -L0 http://169.254.169.254/opc/v2/instance/metadata/oke_init_script | base64 --decode > /var/run/oke-init.sh
    bash /var/run/oke-init.sh --kubelet-extra-args "--register-with-taints=nvidia.com/gpu-only=true:NoSchedule"
    touch /var/log/oke.done
  EOT
  )

  cluster_autoscaler_configs = {
    authType                 = "workload"
    balanceSimilarNodeGroups = "true"
    balancingIgnoreLabel     = "oci.oraclecloud.com/fault-domain"
    nodeSelectors            = "{\"role\": \"system\"}"
    nodeGroupAutoDiscovery   = "clusterId:${oci_containerengine_cluster.oke.id},compartmentId:${var.compartment_ocid},nodepoolTags:cluster_autoscaler=enabled,min:${var.gpu_pool_min_size},max:${var.gpu_pool_max_size}"
    numOfReplicas            = tostring(var.autoscaler_replicas)
    maxNodeProvisionTime     = var.autoscaler_max_node_provision_time
    scaleDownDelayAfterAdd   = var.autoscaler_scale_down_delay_after_add
    scaleDownUnneededTime    = var.autoscaler_scale_down_unneeded_time
  }

  autoscaler_policy_statements = [
    "Allow any-user to manage cluster-node-pools in compartment id ${var.compartment_ocid} where ALL {request.principal.type='workload', request.principal.namespace='kube-system', request.principal.service_account='cluster-autoscaler', request.principal.cluster_id='${oci_containerengine_cluster.oke.id}'}",
    "Allow any-user to manage instance-family in compartment id ${var.compartment_ocid} where ALL {request.principal.type='workload', request.principal.namespace='kube-system', request.principal.service_account='cluster-autoscaler', request.principal.cluster_id='${oci_containerengine_cluster.oke.id}'}",
    "Allow any-user to use subnets in compartment id ${var.compartment_ocid} where ALL {request.principal.type='workload', request.principal.namespace='kube-system', request.principal.service_account='cluster-autoscaler', request.principal.cluster_id='${oci_containerengine_cluster.oke.id}'}",
    "Allow any-user to read virtual-network-family in compartment id ${var.compartment_ocid} where ALL {request.principal.type='workload', request.principal.namespace='kube-system', request.principal.service_account='cluster-autoscaler', request.principal.cluster_id='${oci_containerengine_cluster.oke.id}'}",
    "Allow any-user to use vnics in compartment id ${var.compartment_ocid} where ALL {request.principal.type='workload', request.principal.namespace='kube-system', request.principal.service_account='cluster-autoscaler', request.principal.cluster_id='${oci_containerengine_cluster.oke.id}'}",
    "Allow any-user to inspect compartments in compartment id ${var.compartment_ocid} where ALL {request.principal.type='workload', request.principal.namespace='kube-system', request.principal.service_account='cluster-autoscaler', request.principal.cluster_id='${oci_containerengine_cluster.oke.id}'}"
  ]
}

resource "oci_core_vcn" "demo" {
  compartment_id = var.compartment_ocid
  cidr_block     = var.vcn_cidr
  display_name   = "${var.cluster_name}-vcn"
  dns_label      = "okedemovcn"
}

resource "oci_core_internet_gateway" "demo" {
  compartment_id = var.compartment_ocid
  display_name   = "${var.cluster_name}-igw"
  vcn_id         = oci_core_vcn.demo.id
  enabled        = true
}

resource "oci_core_route_table" "public" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.demo.id
  display_name   = "${var.cluster_name}-public-rt"

  route_rules {
    destination       = "0.0.0.0/0"
    destination_type  = "CIDR_BLOCK"
    network_entity_id = oci_core_internet_gateway.demo.id
  }
}

resource "oci_core_subnet" "endpoint" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.demo.id
  cidr_block                 = var.endpoint_subnet_cidr
  display_name               = "${var.cluster_name}-endpoint-sn"
  dns_label                  = "okesnep"
  route_table_id             = oci_core_route_table.public.id
  prohibit_public_ip_on_vnic = false
}

resource "oci_core_subnet" "lb" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.demo.id
  cidr_block                 = var.lb_subnet_cidr
  display_name               = "${var.cluster_name}-lb-sn"
  dns_label                  = "okesnlb"
  route_table_id             = oci_core_route_table.public.id
  prohibit_public_ip_on_vnic = false
}

resource "oci_core_subnet" "nodes" {
  compartment_id             = var.compartment_ocid
  vcn_id                     = oci_core_vcn.demo.id
  cidr_block                 = var.node_subnet_cidr
  display_name               = "${var.cluster_name}-nodes-sn"
  dns_label                  = "okesnnode"
  route_table_id             = oci_core_route_table.public.id
  prohibit_public_ip_on_vnic = false
}

resource "oci_core_network_security_group" "cp" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.demo.id
  display_name   = "${var.cluster_name}-cp-nsg"
}

resource "oci_core_network_security_group" "workers" {
  compartment_id = var.compartment_ocid
  vcn_id         = oci_core_vcn.demo.id
  display_name   = "${var.cluster_name}-workers-nsg"
}

resource "oci_core_network_security_group_security_rule" "cp_ingress_bootstrap_12250" {
  network_security_group_id = oci_core_network_security_group.cp.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "NETWORK_SECURITY_GROUP"
  source                    = oci_core_network_security_group.workers.id
  description               = "Workers to control plane bootstrap (12250)"
  tcp_options {
    destination_port_range {
      min = 12250
      max = 12250
    }
  }
}

resource "oci_core_network_security_group_security_rule" "cp_ingress_api_6443_workers" {
  network_security_group_id = oci_core_network_security_group.cp.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "NETWORK_SECURITY_GROUP"
  source                    = oci_core_network_security_group.workers.id
  description               = "Workers to Kubernetes API (6443)"
  tcp_options {
    destination_port_range {
      min = 6443
      max = 6443
    }
  }
}

resource "oci_core_network_security_group_security_rule" "cp_ingress_api_6443_client" {
  network_security_group_id = oci_core_network_security_group.cp.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "CIDR_BLOCK"
  source                    = var.k8s_api_allowed_cidr
  description               = "Client access to public Kubernetes API (6443)"
  tcp_options {
    destination_port_range {
      min = 6443
      max = 6443
    }
  }
}

resource "oci_core_network_security_group_security_rule" "cp_egress_workers_10250" {
  network_security_group_id = oci_core_network_security_group.cp.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination_type          = "NETWORK_SECURITY_GROUP"
  destination               = oci_core_network_security_group.workers.id
  description               = "Control plane to kubelet metrics/health (10250)"
  tcp_options {
    destination_port_range {
      min = 10250
      max = 10250
    }
  }
}

resource "oci_core_network_security_group_security_rule" "cp_egress_workers_12250" {
  network_security_group_id = oci_core_network_security_group.cp.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination_type          = "NETWORK_SECURITY_GROUP"
  destination               = oci_core_network_security_group.workers.id
  description               = "Control plane to worker bootstrap channel (12250)"
  tcp_options {
    destination_port_range {
      min = 12250
      max = 12250
    }
  }
}

resource "oci_core_network_security_group_security_rule" "workers_ingress_from_workers" {
  network_security_group_id = oci_core_network_security_group.workers.id
  direction                 = "INGRESS"
  protocol                  = "all"
  source_type               = "NETWORK_SECURITY_GROUP"
  source                    = oci_core_network_security_group.workers.id
  description               = "Allow worker-to-worker traffic"
}

resource "oci_core_network_security_group_security_rule" "workers_ingress_cp_10250" {
  network_security_group_id = oci_core_network_security_group.workers.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "NETWORK_SECURITY_GROUP"
  source                    = oci_core_network_security_group.cp.id
  description               = "Control plane to kubelet (10250)"
  tcp_options {
    destination_port_range {
      min = 10250
      max = 10250
    }
  }
}

resource "oci_core_network_security_group_security_rule" "workers_ingress_cp_12250" {
  network_security_group_id = oci_core_network_security_group.workers.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "NETWORK_SECURITY_GROUP"
  source                    = oci_core_network_security_group.cp.id
  description               = "Control plane to node bootstrap (12250)"
  tcp_options {
    destination_port_range {
      min = 12250
      max = 12250
    }
  }
}

resource "oci_core_network_security_group_security_rule" "workers_egress_cp_12250" {
  network_security_group_id = oci_core_network_security_group.workers.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination_type          = "NETWORK_SECURITY_GROUP"
  destination               = oci_core_network_security_group.cp.id
  description               = "Workers to control plane bootstrap (12250)"
  tcp_options {
    destination_port_range {
      min = 12250
      max = 12250
    }
  }
}

resource "oci_core_network_security_group_security_rule" "workers_egress_cp_6443" {
  network_security_group_id = oci_core_network_security_group.workers.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination_type          = "NETWORK_SECURITY_GROUP"
  destination               = oci_core_network_security_group.cp.id
  description               = "Workers to Kubernetes API (6443)"
  tcp_options {
    destination_port_range {
      min = 6443
      max = 6443
    }
  }
}

resource "oci_core_network_security_group_security_rule" "workers_egress_internet" {
  network_security_group_id = oci_core_network_security_group.workers.id
  direction                 = "EGRESS"
  protocol                  = "all"
  destination_type          = "CIDR_BLOCK"
  destination               = "0.0.0.0/0"
  description               = "Workers outbound internet"
}

resource "oci_containerengine_cluster" "oke" {
  compartment_id     = var.compartment_ocid
  name               = var.cluster_name
  kubernetes_version = local.kubernetes_version
  vcn_id             = oci_core_vcn.demo.id
  type               = "ENHANCED_CLUSTER"

  endpoint_config {
    subnet_id            = oci_core_subnet.endpoint.id
    is_public_ip_enabled = true
    nsg_ids              = [oci_core_network_security_group.cp.id]
  }

  options {
    service_lb_subnet_ids = [oci_core_subnet.lb.id]

    kubernetes_network_config {
      pods_cidr     = "10.244.0.0/16"
      services_cidr = "10.96.0.0/16"
    }
  }
}

resource "oci_containerengine_node_pool" "system" {
  cluster_id         = oci_containerengine_cluster.oke.id
  compartment_id     = var.compartment_ocid
  name               = "${var.cluster_name}-system"
  kubernetes_version = local.kubernetes_version
  node_shape         = var.system_node_shape

  node_config_details {
    placement_configs {
      availability_domain = local.ad_name
      subnet_id           = oci_core_subnet.nodes.id
    }
    nsg_ids = [oci_core_network_security_group.workers.id]

    size = 1
  }

  node_shape_config {
    ocpus         = var.system_node_ocpus
    memory_in_gbs = var.system_node_memory_gb
  }

  initial_node_labels {
    key   = "role"
    value = "system"
  }

  node_source_details {
    image_id    = local.system_pool_image_id
    source_type = "IMAGE"
  }

  node_pool_cycling_details {
    is_node_cycling_enabled = false
    maximum_surge           = "1"
    maximum_unavailable     = "0"
  }

  ssh_public_key = var.ssh_public_key
}

resource "oci_containerengine_node_pool" "gpu" {
  cluster_id         = oci_containerengine_cluster.oke.id
  compartment_id     = var.compartment_ocid
  name               = "${var.cluster_name}-gpu-autoscaled"
  kubernetes_version = local.kubernetes_version
  node_shape         = var.gpu_node_shape
  freeform_tags = {
    cluster_autoscaler = "enabled"
    maxSize            = tostring(var.gpu_pool_max_size)
    minSize            = tostring(var.gpu_pool_min_size)
  }

  node_config_details {
    placement_configs {
      availability_domain = local.ad_name
      subnet_id           = oci_core_subnet.nodes.id
    }
    nsg_ids = [oci_core_network_security_group.workers.id]

    size = var.gpu_pool_min_size
  }

  initial_node_labels {
    key   = "workload"
    value = "gpu"
  }

  node_source_details {
    image_id    = local.gpu_pool_image_id
    source_type = "IMAGE"
  }

  node_metadata = {
    user_data = local.gpu_pool_user_data
  }

  node_pool_cycling_details {
    is_node_cycling_enabled = false
    maximum_surge           = "1"
    maximum_unavailable     = "0"
  }

  ssh_public_key = var.ssh_public_key

  lifecycle {
    ignore_changes = [
      node_config_details[0].size
    ]
  }
}

resource "oci_containerengine_addon" "cluster_autoscaler" {
  addon_name                       = "ClusterAutoscaler"
  cluster_id                       = oci_containerengine_cluster.oke.id
  remove_addon_resources_on_delete = true

  dynamic "configurations" {
    for_each = local.cluster_autoscaler_configs
    content {
      key   = configurations.key
      value = configurations.value
    }
  }

  depends_on = [oci_containerengine_node_pool.system, oci_containerengine_node_pool.gpu]
}

resource "oci_identity_policy" "cluster_autoscaler" {
  provider       = oci.home
  count          = var.create_autoscaler_policy ? 1 : 0
  compartment_id = var.compartment_ocid
  name           = "${var.cluster_name}-ca-workload-policy"
  description    = "Workload identity policy for OKE Cluster Autoscaler"
  statements     = local.autoscaler_policy_statements
}
