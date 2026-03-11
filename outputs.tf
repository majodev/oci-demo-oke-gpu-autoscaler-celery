output "cluster_id" {
  value = oci_containerengine_cluster.oke.id
}

output "cluster_name" {
  value = oci_containerengine_cluster.oke.name
}

output "system_node_pool_id" {
  value = oci_containerengine_node_pool.system.id
}

output "gpu_node_pool_id" {
  value = oci_containerengine_node_pool.gpu.id
}

output "autoscaler_policy_name" {
  value = try(oci_identity_policy.cluster_autoscaler[0].name, null)
}

output "kubeconfig_command" {
  value = "oci ce cluster create-kubeconfig --cluster-id ${oci_containerengine_cluster.oke.id} --file $HOME/.kube/config --region ${var.region} --token-version 2.0.0 --kube-endpoint PUBLIC_ENDPOINT"
}
