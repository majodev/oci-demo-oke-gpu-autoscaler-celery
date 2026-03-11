How to Distribute Tasks in Kubernetes Using Celery
Emmanuel Davidson
Emmanuel Davidson
3 min read
·
Nov 29, 2024

Press enter or click to view image in full size

Kubernetes Pods. This article will guide you through leveraging the KubernetesPodOperatorCallback to dynamically create and manage Celery workers during task execution, providing scalability, fault tolerance, and efficient resource usage.
What is a KubernetesPodOperator Callback?

Callbacks in the KubernetesPodOperator allow you to define actions triggered by specific Pod events, such as creation, completion, or failure. This capability is especially useful in dynamic workflows, where resources like Celery workers must be created and managed programmatically.

For example:

    on_pod_creation: Triggered when the orchestrator Pod starts. Use it to create necessary Secrets and dynamically spawn Celery worker Pods.
    on_pod_completion: Triggered after the orchestrator Pod completes its task. Use it for cleanup, such as deleting worker Pods and Secrets.

Benefits of Callbacks for Dynamic Celery Worker Management
Key Advantages:

    Dynamic Scaling: Workers are created as needed, avoiding pre-allocation of resources.
    Resource Efficiency: Workers are terminated post-execution, preventing idle resource usage.
    Isolation: Separate task groups into isolated worker Pods, improving fault tolerance.

Workflow Overview

This workflow demonstrates how to manage Celery workers using KubernetesPodOperator callbacks:
Get Emmanuel Davidson’s stories in your inbox

Join Medium for free to get updates from this writer.

Remember me for faster sign in

Pod Initialization:

    The orchestrator Pod captures metadata (e.g., unique_name, namespace).
    A Kubernetes Secret is created to store sensitive environment variables.
    Celery worker Pods are dynamically created and labeled for easy identification.

Task Submission:

    The orchestrator Pod submits tasks to the Celery task queue.

Pod Completion:

    The on_pod_completion callback deletes the Kubernetes Secret and all associated worker Pods.

Failure Handling:

    The on_pod_failure callback ensures cleanup even if the orchestrator Pod fails.

Architecture Overview

    Airflow: Triggers the orchestrator Pod using the KubernetesPodOperator.
    Orchestrator Pod: Submits tasks to the Celery queue and creates worker Pods.
    Celery Workers: Execute tasks from the queue.
    Kubernetes: Manages orchestrator and worker Pods, handling scaling and resource allocation.

Implementation
Prerequisites

    Kubernetes cluster (e.g., GKE, EKS, or Minikube).
    Airflow setup with the Kubernetes provider.
    Docker images for the orchestrator and Celery workers.
    Message broker (e.g., Redis) running in the cluster.

Airflow DAG Example

Below is an Airflow DAG that dynamically manages Celery workers:

from airflow import DAG
from datetime import datetime, timedelta
from airflow.providers.cncf.kubernetes.operators.pod import KubernetesPodOperator
from kubernetes import client as k8s
import uuid

# Generate a unique name for each run
unique_name = f"celery-task-{uuid.uuid4().hex[:5]}"
default_args = {
    "owner": "airflow",
    "start_date": datetime(2024, 11, 1),
    "retries": 1,
    "retry_delay": timedelta(minutes=5),
}
dag = DAG(
    "distributed_tasks_k8s_celery",
    default_args=default_args,
    schedule_interval=None,
    max_active_runs=1,
    catchup=False,
)
orchestrator = KubernetesPodOperator(
    task_id="run_orchestrator",
    namespace="airflow",
    image="your_orchestrator_image",
    name=f"{unique_name}-orchestrator",
    cmds=["python"],
    arguments=["orchestrator.py"],
    labels={"app": "distributed_tasks", "unique_name": unique_name},
    env_from=[
        k8s.V1EnvFromSource(secret_ref=k8s.V1SecretEnvSource(name="celery-secrets")),
    ],
    get_logs=True,
    dag=dag,
    callbacks=Callback
)

Orchestrator Logic

The orchestrator Pod creates Celery worker Pods and submits tasks to the Celery queue.

from kubernetes import client as k8s
from celery import Celery
import os

celery_app = Celery('tasks', broker=os.getenv("REDIS_URL"))

for task in tasks:
    celery_app.send_task(task, args=["arg1", "arg2"])

Callback Logic

Implement callbacks to manage Pod lifecycle events:

def create_worker_pod(pod_name, namespace, unique_name):
    """Create a Celery worker pod."""
    return k8s.V1Pod(
        metadata=k8s.V1ObjectMeta(name=pod_name, labels={"group": unique_name}),
        spec=k8s.V1PodSpec(
            containers=[
                k8s.V1Container(
                    name="celery-worker",
                    image="your_celery_worker_image",
                    command=["celery", "-A", "tasks", "worker"],
                    env=[k8s.V1EnvVar(name="REDIS_URL", value=os.getenv("REDIS_URL"))],
                )
            ],
            restart_policy="Never",
        ),
    )


class Callback(KubernetesPodOperatorCallback):
    @staticmethod
    def on_pod_creation(pod, client, *args, **kwargs):
        # Create worker Pods dynamically
        unique_name = pod.metadata.labels["unique_name"]
        namespace = pod.metadata.namespace
        for i in range(3):
            pod_name = f"{unique_name}-worker-{i}"
            worker_pod = create_worker_pod(pod_name, namespace, unique_name)
            client.create_namespaced_pod(namespace, body=worker_pod)
@staticmethod
    def on_pod_completion(pod, client, *args, **kwargs):
        # Clean up worker Pods and Secrets
        unique_name = pod.metadata.labels["unique_name"]
        namespace = pod.metadata.namespace
        client.delete_collection_namespaced_pod(
            namespace=namespace, label_selector=f"group={unique_name}"
        )

Considerations

    Secrets: Use Kubernetes Secrets to manage sensitive data.
    Scaling: Use Horizontal Pod Autoscalers to scale workers based on workload.
    Fault Tolerance: Handle Pod failures using retries and robust failure callbacks.
    Monitoring: Use tools like Prometheus or for logging and metrics.

Summary

By leveraging KubernetesPodOperatorCallback, you can dynamically create and manage Celery workers in Kubernetes, streamlining task distribution and resource management. This approach provides a scalable, fault-tolerant solution for handling distributed workloads in Kubernetes.

By leveraging KubernetesPodOperatorCallback, you can dynamically create and manage Celery workers in Kubernetes, streamlining task distribution and resource management. This approach provides a scalable, fault-tolerant solution for handling distributed workloads in Kubernetes.