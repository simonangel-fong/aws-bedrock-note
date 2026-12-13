```sh
terraform -chdir=terraform/project init --backend-config=backend.tfvars
terraform -chdir=terraform/project init --backend-config=backend.tfvars -reconfigure
terraform -chdir=terraform/project fmt && terraform -chdir=terraform/project validate
terraform -chdir=terraform/project plan

terraform -chdir=terraform/project apply -auto-approve

terraform -chdir=terraform/project refresh
terraform -chdir=terraform/project state list
terraform -chdir=terraform/project output
```

```sh
python -m venv .venv
python.exe -m pip install --upgrade pip

pip install boto3

```
