# Розгортання та перевірка в AWS

Команди розраховані на PowerShell і виконуються з каталогу `Project`. Потрібні Terraform 1.x від 1.5, AWS CLI, kubectl, Helm, Git та доступ до AWS. Для локального запуску потрібен Docker Compose. Усі AWS-ресурси створюються в us-west-2. Робота EKS, EC2, RDS, NAT Gateway та інших ресурсів оплачується.

**Для нового розгортання** пройдіть кроки 1–4. Для вже розгорнутого середовища з налаштованим backend переходьте до перевірок. Не створюйте другий локальний стан bootstrap для наявного бакета.

## 1. Сховище стану

Перевірте обліковий запис AWS. У разі використання власного форку змініть URL Git у Jenkinsfile, modules/jenkins/values.yaml і modules/argo_cd/argo_cd.tf. Перевірте доступність версії EBS CSI, зазначеної в modules/eks/variables.tf.

```powershell
aws sts get-caller-identity
aws eks describe-addon-versions --region us-west-2 --addon-name aws-ebs-csi-driver --kubernetes-version 1.37 --query 'addons[].addonVersions[].addonVersion'
terraform -chdir=bootstrap init
terraform -chdir=bootstrap plan
terraform -chdir=bootstrap apply
```

Збережіть локальний `bootstrap/terraform.tfstate` поза Git. Він потрібен для керування бакетом і таблицею. Для нового середовища без попереднього стану основного проєкту:

```powershell
$bucket = terraform -chdir=bootstrap output -raw bucket_name
$table = terraform -chdir=bootstrap output -raw dynamodb_table_name
@"
bucket = "$bucket"
dynamodb_table = "$table"
"@ | Set-Content backend.s3.hcl -Encoding ASCII
terraform init '-backend-config=backend.s3.hcl'
terraform validate
```

Ключ у S3 — `goit-final/terraform.tfstate`. Параметр dynamodb_table застарілий, але його збережено відповідно до вимог завдання.

## 2. Інфраструктура і база даних

Для обох етапів використовуйте той самий файл параметрів RDS. Перед застосуванням перевіряйте план, зокрема заміни й видалення.

```powershell
terraform plan '-var-file=terraform.tfvars.example' '-var-file=infrastructure.tfvars.example'
terraform apply '-var-file=terraform.tfvars.example' '-var-file=infrastructure.tfvars.example'
$cluster = terraform output -raw eks_cluster_name
aws eks update-kubeconfig --region us-west-2 --name $cluster
kubectl config current-context
kubectl get nodes
kubectl get pods -n kube-system
.\scripts\sync-db-secret.ps1
kubectl get secret django-db -n default
```

Очікуються два вузли Ready та Secret django-db з одним ключем. Після зміни пароля RDS повторіть синхронізацію та перезапустіть Pod застосунку.

## 3. CI/CD та моніторинг

```powershell
terraform plan '-var-file=terraform.tfvars.example' '-var-file=ci-cd.tfvars.example'
terraform apply '-var-file=terraform.tfvars.example' '-var-file=ci-cd.tfvars.example'
helm list -A
kubectl get all -n jenkins
kubectl get all -n argocd
kubectl get all -n monitoring
kubectl top nodes
```

Другий набір параметрів вмикає Jenkins, Argo CD, Prometheus, Grafana та Metrics Server. Зберігайте його для подальших змін, доки ці компоненти потрібні.

Запускайте кожен port-forward в окремому терміналі. Порт 18080 обрано через зайнятий локальний порт 8080. Для Argo CD використовується HTTPS.

```powershell
kubectl -n jenkins port-forward svc/jenkins 18080:8080
kubectl -n argocd port-forward svc/argo-cd-argocd-server 18081:443
kubectl -n monitoring port-forward svc/grafana 13000:80
```

| Інтерфейс | Користувач | Namespace / Secret / ключ пароля |
|---|---|---|
| [Jenkins](http://localhost:18080) | admin | jenkins / jenkins / jenkins-admin-password |
| [Argo CD](https://localhost:18081) | admin | argocd / argocd-initial-admin-secret / password |
| [Grafana](http://localhost:13000) | admin | monitoring / grafana / admin-password |

Початкові паролі беріть локально з указаних Secret. Не додавайте їх у звіт чи Git.

1. У Jenkins створіть облікові дані типу Username with password з ID `github-gitops`. Вкажіть ім’я GitHub та токен з правом Contents: Read and write лише для цільового репозиторію.
2. Відкрийте django-ci → Build with Parameters. Порівняйте ECR_REPOSITORY з `terraform output -raw ecr_repository_url` і запустіть збірку.
3. У порожньому ECR до першої успішної збірки можливий ImagePullBackOff. Перевірте SUCCESS та появу нового коміту від Jenkins. Дочекайтеся синхронізації цієї ревізії в Argo CD.
4. Перевірте готовність застосунку й виконайте міграції один раз для поточної версії.

```powershell
kubectl -n argocd get applications
kubectl -n default rollout status deployment/django-app --timeout=180s
kubectl -n default exec deployment/django-app -- python manage.py migrate --noinput
kubectl -n default get pods,svc,hpa
kubectl -n default port-forward svc/django-app 8000:80
```

Перевірте [Django](http://localhost:8000/admin/login/). У Grafana відкрийте Dashboards → Kubernetes / Compute Resources / Cluster та перевірте графіки CPU і пам’яті.

## 4. Перевірка HPA

Виконуйте тільки у власному навчальному кластері. Генератор працює до видалення Pod. Після збільшення кількості реплік натисніть Ctrl+C та обов’язково виконайте команду видалення.

```powershell
kubectl -n default run load-generator --image=busybox:1.36 --restart=Never -- /bin/sh -c "while true; do wget -q -O /dev/null http://django-app/admin/login/; done"
kubectl -n default get hpa -w
```

```powershell
kubectl -n default delete pod load-generator --ignore-not-found
kubectl -n default get hpa,pods
```

## 5. Завершення роботи

Перед видаленням перевірте обліковий запис, контекст, стан Terraform і потребу в резервних копіях. Для навчальної RDS ввімкнено skip_final_snapshot, а ECR дозволяє видалення з образами. Збережіть потрібні дані заздалегідь.

1. Зупиніть генератор і port-forward. Переконайтеся, що немає активних збірок. Синхронізуйте локальну гілку після коміту Jenkins.
2. Спочатку вимкніть сервіси в робочому EKS. Перевірте план і застосуйте його тільки якщо видалення обмежене ресурсами другого етапу.

```powershell
terraform plan '-var-file=terraform.tfvars.example' '-var-file=infrastructure.tfvars.example'
terraform apply '-var-file=terraform.tfvars.example' '-var-file=infrastructure.tfvars.example'
helm list -A
kubectl get pvc -A
kubectl get pv
kubectl get svc -A
```

3. Перевірте, чи видалено диски Jenkins та балансувальники проєкту. Після перевірки плану основної інфраструктури підтвердьте видалення лише ресурсів цього проєкту.

```powershell
terraform plan -destroy '-var-file=terraform.tfvars.example' '-var-file=infrastructure.tfvars.example'
terraform destroy '-var-file=terraform.tfvars.example' '-var-file=infrastructure.tfvars.example'
terraform state list
```

4. Перевірте в AWS залишкові EC2, EBS, RDS, EKS, NAT Gateway, Elastic IP і балансувальники. Відкличте окремий тимчасовий токен Jenkins, якщо він більше не потрібен.
5. Bootstrap має незалежний локальний стан. Якщо сховище більше не потрібне, збережіть захищену копію стану, від’єднайте основний проєкт від S3 через міграцію backend у local та перевірте її. Переконайтеся, що бакет і таблицю більше ніхто не використовує. Для повного видалення бакета потрібно окремо видалити всі непотрібні версії об’єктів і маркери видалення. Лише після цього перегляньте `terraform -chdir=bootstrap plan -destroy` і виконайте `terraform -chdir=bootstrap destroy`.

Якщо запис стану перервався, збережіть аварійний файл і порівняйте його з віддаленим станом перед повторним запуском. Не видаляйте блокування активного процесу.
