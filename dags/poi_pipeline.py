from datetime import datetime, timedelta

from airflow.sdk import DAG
from airflow.providers.standard.operators.bash import BashOperator

DBT = "cd /workspaces/poi-de-capstone && ~/venvs/dbt/bin/dbt"

with DAG(
    dag_id="poi_pipeline",
    start_date=datetime(2026, 12, 1),
    schedule=None,
    catchup=False,
    default_args={"retries": 2, "retry_delay": timedelta(minutes=5)},
) as dag:

    dbt_stg = BashOperator(
        task_id="dbt_stg",
        bash_command=f"{DBT} run --select staging",
    )
    dbt_int = BashOperator(
        task_id="dbt_int",
        bash_command=f"{DBT} run --select intermediate",
    )
    dbt_snap = BashOperator(
        task_id = "dbt_snap",
        bash_command = f"{DBT} snapshot",
    )
    dbt_marts = BashOperator(
        task_id="dbt_marts",
        bash_command=f"{DBT} run --select marts",
    )
    dbt_test = BashOperator(
        task_id = "dbt_test",
        bash_command = f"{DBT} test",
    )
    dbt_stg >> dbt_int >> dbt_snap >> dbt_marts >> dbt_test