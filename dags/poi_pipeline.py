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