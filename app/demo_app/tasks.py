import os
import uuid
from typing import Any

from kubernetes import client, config
from kubernetes.client.exceptions import ApiException

from .celery_app import celery_app

DEFAULT_GPU_IMAGE = (
    "docker.io/nvidia/cuda@sha256:"
    "8767a245ed2c481eb245d8f6c625accc3788e1fb8612403d6b4cd4645a4f09c7"
)


@celery_app.task(name="demo_app.submit_gpu_job")
def submit_gpu_job(
    namespace: str = "default",
    name_prefix: str = "celery-gpu",
    ttl_seconds_after_finished: int = 300,
    active_deadline_seconds: int = 600,
    hold_seconds: int = 120,
) -> dict[str, Any]:
    """Submit one GPU job to Kubernetes."""
    config.load_kube_config()
    batch = client.BatchV1Api()

    job_name = f"{name_prefix}-{uuid.uuid4().hex[:8]}"
    image = os.getenv("GPU_JOB_IMAGE", DEFAULT_GPU_IMAGE)

    command = [
        "/bin/bash",
        "-lc",
        (
            "set -euxo pipefail; "
            "echo 'GPU job from Celery started'; "
            "nvidia-smi; "
            "nvidia-smi --query-gpu=driver_version,gpu_name,uuid --format=csv,noheader; "
            f"sleep {hold_seconds};"
        ),
    ]

    job_manifest = client.V1Job(
        metadata=client.V1ObjectMeta(name=job_name, labels={"app": "celery-gpu-demo"}),
        spec=client.V1JobSpec(
            backoff_limit=0,
            ttl_seconds_after_finished=ttl_seconds_after_finished,
            template=client.V1PodTemplateSpec(
                metadata=client.V1ObjectMeta(labels={"app": "celery-gpu-demo"}),
                spec=client.V1PodSpec(
                    restart_policy="Never",
                    active_deadline_seconds=active_deadline_seconds,
                    node_selector={"workload": "gpu"},
                    tolerations=[
                        client.V1Toleration(
                            key="nvidia.com/gpu-only",
                            operator="Equal",
                            value="true",
                            effect="NoSchedule",
                        )
                    ],
                    containers=[
                        client.V1Container(
                            name="gpu-check",
                            image=image,
                            image_pull_policy="IfNotPresent",
                            command=command,
                            resources=client.V1ResourceRequirements(
                                requests={"cpu": "500m", "memory": "1Gi", "nvidia.com/gpu": "1"},
                                limits={"cpu": "500m", "memory": "1Gi", "nvidia.com/gpu": "1"},
                            ),
                        )
                    ],
                ),
            ),
        ),
    )

    try:
        created = batch.create_namespaced_job(namespace=namespace, body=job_manifest)
    except ApiException as exc:
        return {
            "submitted": False,
            "namespace": namespace,
            "job_name": job_name,
            "status": exc.status,
            "reason": exc.reason,
            "body": exc.body,
        }

    return {
        "submitted": True,
        "namespace": namespace,
        "job_name": created.metadata.name,
        "uid": created.metadata.uid,
        "image": image,
    }
