import argparse

from demo_app.tasks import submit_gpu_job


def main() -> None:
    parser = argparse.ArgumentParser(description="Queue a GPU Kubernetes job via Celery")
    parser.add_argument("--namespace", default="default")
    parser.add_argument("--name-prefix", default="celery-gpu")
    parser.add_argument("--hold-seconds", type=int, default=120)
    parser.add_argument("--ttl-seconds-after-finished", type=int, default=300)
    parser.add_argument("--active-deadline-seconds", type=int, default=600)
    args = parser.parse_args()

    async_result = submit_gpu_job.delay(
        namespace=args.namespace,
        name_prefix=args.name_prefix,
        hold_seconds=args.hold_seconds,
        ttl_seconds_after_finished=args.ttl_seconds_after_finished,
        active_deadline_seconds=args.active_deadline_seconds,
    )
    print(f"Queued Celery task: {async_result.id}")


if __name__ == "__main__":
    main()
