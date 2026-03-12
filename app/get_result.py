import argparse

from demo_app.celery_app import celery_app


def main() -> None:
    parser = argparse.ArgumentParser(description="Read result of a Celery task")
    parser.add_argument("task_id")
    args = parser.parse_args()

    result = celery_app.AsyncResult(args.task_id)
    print(f"state={result.state}")
    if result.ready():
        print(result.result)


if __name__ == "__main__":
    main()
