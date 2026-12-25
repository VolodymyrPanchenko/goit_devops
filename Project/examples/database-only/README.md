# Окремий запуск БД

Цей приклад створює лише базу даних і її групи в **наявній VPC**.
Підтримуються PostgreSQL і MySQL; [таблиця сумісності](../../docs/rds.md#як-змінити-тип-бд-рушій-версію-та-клас) наведена в описі модуля RDS.
EKS, NAT, ECR, Jenkins і Argo CD не створюються. State локальний у цьому каталозі,
окремо від основного проєкту. Не копіюй сюди state вже розгорнутої Aurora.

## 1. Налаштування

Потрібні дві приватні підмережі однієї VPC в різних зонах доступності.
Їхні ID можна взяти з консолі AWS або наявного Terraform state.

Із цього каталогу виконай:

```powershell
Copy-Item terraform.tfvars.example terraform.tfvars
```

У `terraform.tfvars` заміни `vpc_id` і `subnet_ids` на справжні значення.
Залиш унікальне ім'я `lesson-db-standalone`, щоб не конфліктувати з основною БД.
Не перезаписуй наявний файл своїх налаштувань.

## 2. Перевірка й запуск RDS

```powershell
terraform init
terraform fmt -check
terraform validate
terraform plan
terraform apply
terraform output
```

За замовчуванням створюється RDS PostgreSQL 16, `db.t3.micro`, зашифрований
gp3 диск 20 ГіБ, база `appdb`, користувач `dbadmin`.
Пароль генерує RDS і зберігає в Secrets Manager; ARN є в outputs.
План має містити лише ресурси `module.rds`, без змін мережі або EKS.
`apply` створює платні ресурси.

## 3. Варіант Aurora

Заміни в `terraform.tfvars` одночасно:

```hcl
use_aurora             = true
engine_version         = "16.13"
parameter_group_family = "aurora-postgresql16"
instance_class         = "db.t4g.medium"
```

Потім знову виконай plan. Якщо RDS уже створена цим прикладом, перемикання
видалить її та створить порожню Aurora; дані автоматично не переносяться.

## 4. Перевірка

Для RDS:

```powershell
aws rds describe-db-instances --db-instance-identifier lesson-db-standalone --region us-west-2 --query "DBInstances[0].{Status:DBInstanceStatus,Public:PubliclyAccessible,Encrypted:StorageEncrypted}" --output table
terraform plan
```

Очікується `available`, `Public=False`, `Encrypted=True`, а в plan - `No changes`.
Для Aurora ідентифікатор кластера буде `lesson-db-standalone-aurora`,
writer - `lesson-db-standalone-aurora-writer`.

Для SQL-підключення потрібен клієнт із доступом до приватної мережі.
Його Security Group можна додати до `allowed_security_group_ids` у форматі
`{ app = "sg-..." }`. Порожня мапа залишає вхідний доступ закритим.

## 5. Видалення

```powershell
terraform destroy
```

Видаляється лише БД та її групи з цього state; наявна VPC зберігається.
За навчальних налаштувань фінальний знімок не створюється.
Для збереження даних додай у блок `module "rds"` файлу `main.tf` параметри
`skip_final_snapshot = false` і `final_snapshot_identifier` з унікальним ім'ям знімка
та виконай `terraform apply` до видалення. Ці параметри не оголошено змінними
цього прикладу, тому їх додавання лише до `terraform.tfvars` не змінює налаштувань БД.
