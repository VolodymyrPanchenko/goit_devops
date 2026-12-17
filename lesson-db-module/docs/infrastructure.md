# DevOps AWS: проєкт 8-9 і модуль БД

Об'єднано робочі модулі з гілки `lesson-8-9` та модуль RDS / Aurora.
Використовується одна VPC: EKS і БД розміщуються у приватних підмережах,
а NAT Gateway забезпечує вихід вузлів EKS до інтернету.

**Потрібна лише окрема БД?** Дивись [покрокову інструкцію](../examples/database-only/README.md).
Приклад має власний локальний state і не розгортає EKS, Jenkins або Argo CD.

## Структура

```text
lesson-db-module/
├── backend.tf               # S3 backend: новий ключ state
├── backend.s3.hcl.example    # Приклад імен бакета та таблиці
├── main.tf                  # VPC, ECR, EKS, RDS, Jenkins, Argo CD
├── providers.tf             # AWS, Helm і Kubernetes providers
├── versions.tf              # Єдині вимоги до версій providers
├── variables.tf
├── outputs.tf
├── bootstrap/               # Окремий локальний state для S3 / DynamoDB
├── modules/
│   ├── s3-backend/
│   ├── vpc/                 # Приватні/публічні підмережі, IGW, NAT
│   ├── ecr/
│   ├── eks/                 # EKS, node group, OIDC, EBS CSI
│   ├── jenkins/             # Helm, Kaniko, IRSA для ECR
│   ├── argo_cd/             # Helm і GitOps Application
│   └── rds/                 # RDS або Aurora з одним writer
├── charts/django-app/       # Helm-чарт застосунку
├── django/                  # Застосунок і Dockerfile
├── Jenkinsfile
├── scripts/sync-db-secret.ps1
└── examples/database-only/  # Окреме встановлення БД у готовій VPC
```

Основа перенесення: гілка `lesson-8-9`, коміт `4eed43c` цього репозиторію.
Поточні адреси ресурсів VPC й Aurora збережено. Мережу з попереднього завдання
не дубльовано: NAT і EKS підключено до вже використаного модуля VPC.
Prometheus і Grafana не включено - це наступна тема.

Усі наведені команди виконуються з кореня каталогу `lesson-db-module`.

## Передумови

Terraform >= 1.5, AWS CLI, Helm, kubectl і налаштовані облікові дані AWS.
Регіон прикладів - `us-west-2`. Версії providers у lock-файлі: AWS 6.74.0,
Helm 3.3.0, Kubernetes 2.38.0; є хеші Windows, Linux і macOS.

Розгортання виконується у два етапи: спочатку AWS/EKS, потім Helm-сервіси.
Helm і Kubernetes providers потребують уже доступного API EKS.
`enable_ci_cd=false` залишає Jenkins і Argo CD вимкненими на першому етапі.

## State і bootstrap

У кореневому `backend.tf` задано **новий** ключ:
`lesson-db-module/terraform.tfstate`. Ключ `lesson-5/terraform.tfstate` не використовується.
Бакет і таблицю створює `bootstrap/` з окремим локальним state,
тому вони не видаляються разом з основною інфраструктурою.

```powershell
terraform -chdir=bootstrap init
terraform -chdir=bootstrap plan
terraform -chdir=bootstrap apply
```

За замовчуванням бакет має ім'я `lesson-db-module-state-<AWS account ID>`,
таблиця - `lesson-db-module-locks`. Імена відрізняються від попереднього завдання.
Якщо вони вже зайняті ресурсами поза цим state, задай інші через змінні bootstrap
або спочатку імпортуй наявні ресурси; повторне створення не замінює import.

Після створення отримай імена та сформуй локальний конфіг:

```powershell
$bucket = terraform -chdir=bootstrap output -raw bucket_name
$table = terraform -chdir=bootstrap output -raw dynamodb_table_name
@"
bucket = "$bucket"
dynamodb_table = "$table"
"@ | Set-Content backend.s3.hcl
```

Для вже наявного локального state спочатку зроби резервну копію, потім мігруй:

```powershell
Copy-Item terraform.tfstate terraform.tfstate.before-s3
terraform init -migrate-state '-backend-config=backend.s3.hcl'
```

Для нового checkout без локального state:

```powershell
terraform init '-backend-config=backend.s3.hcl'
```

Звичайний запуск використовує `terraform init`, а не `init -backend=false`.
Останній придатний лише для перевірки конфігурації без підключення backend.
Не змінюй backend на старий ключ state і не копіюй старий state 8-9 поверх поточного.
DynamoDB locking залишено відповідно до навчальної структури.

## Етап 1: AWS, EKS і БД

Варіант із поточною Aurora:

```powershell
terraform fmt -check -recursive
terraform validate
terraform plan '-var-file=aurora.tfvars.example' '-var-file=infrastructure.tfvars.example'
terraform apply '-var-file=aurora.tfvars.example' '-var-file=infrastructure.tfvars.example'
```

Для звичайної RDS замість `aurora.tfvars.example` використовуй `terraform.tfvars.example`.
Файл `infrastructure.tfvars.example` задає `enable_ci_cd=false` і EKS 1.37.
Приватні підмережі зберігаються; додаються NAT і теги виявлення підмереж для EKS.
Security Group БД дозволяє підключення від стандартної Security Group кластера,
яку EKS також призначає вузлам managed node group. Порт БД у публічний доступ не відкривається.

Після створення EKS налаштуй контекст і передай пароль БД у Kubernetes Secret:

```powershell
$cluster = terraform output -raw eks_cluster_name
aws eks update-kubeconfig --name $cluster --region us-west-2
./scripts/sync-db-secret.ps1
```

Скрипт читає пароль із Secrets Manager у пам'ять і передає його в Secret `django-db`
простору `default`. Пароль не записується в Git або Terraform state.
Повторюй синхронізацію після ротації пароля й перезапускай відповідні pod-и.
Приклад Django розрахований на PostgreSQL; гілка MySQL підтримується модулем БД,
але для Django потребує іншого драйвера й налаштування рушія.

## Етап 2: Jenkins і Argo CD

```powershell
terraform plan '-var-file=aurora.tfvars.example' '-var-file=ci-cd.tfvars.example'
terraform apply '-var-file=aurora.tfvars.example' '-var-file=ci-cd.tfvars.example'
```

У наступних plan/apply/destroy використовуй той самий режим БД та `enable_ci_cd`.
Без `ci-cd.tfvars.example` Terraform запропонує видалити Helm-сервіси.

Jenkins має job `django-ci`, шлях `lesson-db-module/Jenkinsfile`, гілку
`lesson-db-module` і параметр ECR_REPOSITORY з URL створеного ECR.
У Jenkins потрібно вручну створити credential типу Username with password
з ID `github-gitops`: GitHub username і токен з правом запису до цього репозиторію.
Токен у коді та Terraform відсутній. Перший build запускається вручну.
Автоматичне опитування SCM не ввімкнено, щоб коміт image.tag у цю саму гілку
не запускав нескінченний цикл збірок.

Pipeline збирає Django через Kaniko, надсилає образ до ECR і змінює лише image.tag
у `lesson-db-module/charts/django-app/values.yaml` гілки `lesson-db-module`.
Argo CD відстежує цей шлях і гілку. Адреса БД, ім'я, користувач і ECR передаються
через параметри Application; пароль читається з Kubernetes Secret.
До першої збірки образу застосунок може мати ImagePullBackOff.
Після запуску виконай міграції Django: `kubectl exec deployment/django-app -- python manage.py migrate`.

Перевірка сервісів через port-forward:

```powershell
kubectl -n jenkins port-forward svc/jenkins 8080:8080
kubectl -n argocd port-forward svc/argo-cd-argocd-server 8081:443
```

Ці команди виконуються в окремих терміналах: Jenkins `http://localhost:8080`,
Argo CD `https://localhost:8081`. Паролі сервісів створюються Helm-чартами;
їх можна отримати з Kubernetes Secrets після встановлення.

HPA чарта Django потребує Metrics Server. Цей проєкт його не встановлює;
без Metrics Server автомасштабування за CPU не працюватиме.

## Модуль БД

Приклад окремого використання та запуску: [examples/database-only](../examples/database-only/README.md).
Для наявної мережі обов'язкові `name`, `vpc_id`, `subnet_ids`.

- `name` - унікальний префікс імен БД та її груп, наприклад `example-db`.
- `vpc_id` - ID наявної VPC, у якій створюється Security Group БД.
- `subnet_ids` - список ID приватних підмереж цієї VPC щонайменше у двох різних зонах доступності.

Вхід `allowed_security_group_ids` самого модуля - мапа `{ client = "sg-..." }`;
ключі відомі під час plan, значення можуть надходити з EKS.
Коренева змінна з тим самим ім'ям залишається набором додаткових відомих ID.

Мінімальне підключення в проєкті з уже визначеним модулем VPC:

```hcl
module "rds" {
  source                 = "./modules/rds"
  name                   = "example-db"
  vpc_id                 = module.vpc.vpc_id
  subnet_ids             = module.vpc.private_subnet_ids
  use_aurora             = false
  engine                 = "postgres"
  engine_version         = "16"
  parameter_group_family = "postgres16"
  instance_class         = "db.t3.micro"
}
```

| Змінна кореневого проєкту | Тип | За замовчуванням | Призначення |
| --- | --- | --- | --- |
| aws_region | string | us-west-2 | Регіон AWS |
| project_name | string | lesson-db-module | Префікс і тег проєкту |
| vpc_cidr | string | 10.20.0.0/16 | CIDR спільної VPC |
| availability_zones | list(string) | us-west-2a, us-west-2b | Дві зони доступності |
| use_aurora | bool | false | false: RDS; true: Aurora + writer |
| engine | string | postgres | postgres або mysql |
| engine_version | string | 16 | Версія рушія |
| parameter_group_family | string | postgres16 | Сімейство параметрів |
| instance_class | string | db.t3.micro | Клас; для Aurora з прикладу db.t4g.medium |
| allocated_storage | number | 20 | gp3 диск RDS у ГіБ; Aurora не використовує |
| db_name | string | appdb | Ім'я БД |
| username | string | dbadmin | Головний користувач |
| multi_az | bool | false | Резервний інстанс звичайної RDS |
| backup_retention_period | number | 1 | RDS: 0-35, Aurora: 1-35 днів |
| allowed_security_group_ids | set(string) | [] | Додаткові клієнти БД, крім EKS |
| db_parameters | map(object) | {} | Перевизначення параметрів інстанса |
| cluster_parameters | map(object) | {} | Параметри кластера Aurora |
| deletion_protection | bool | false | Захист від видалення |
| skip_final_snapshot | bool | true | Пропустити фінальний знімок навчальної БД |
| final_snapshot_identifier | string або null | null | Ім'я знімка за skip_final_snapshot=false |
| eks_version | string | 1.37 | Версія Kubernetes |
| enable_ci_cd | bool | false | Другий етап: Jenkins та Argo CD |

### Зміна типу БД та рушія

Змінюй узгоджено `use_aurora`, `engine`, `engine_version`, `parameter_group_family`
та `instance_class`. Підтримувані комбінації сімейств:

| Тип БД | use_aurora | engine | parameter_group_family | engine_version |
| --- | --- | --- | --- | --- |
| RDS PostgreSQL | false | postgres | postgres16 | 16 або доступна повна мінорна версія |
| Aurora PostgreSQL | true | postgres | aurora-postgresql16 | 16.13 |
| RDS MySQL | false | mysql | mysql8.0 | 8.0 або доступна повна мінорна версія |
| Aurora MySQL | true | mysql | aurora-mysql8.0 | Повна версія AWS виду 8.0.mysql_aurora.3.x.y |

Для RDS у прикладі використано `db.t3.micro`, для Aurora - `db.t4g.medium`.
Доступність конкретної версії й класу потрібно перевірити в обраному регіоні.
Для MySQL також узгодь `db_parameters`: параметри PostgreSQL до нього не застосовуються.
Перемикання RDS/Aurora замінює базу й не переносить дані.
Базові параметри PostgreSQL: max_connections=100, log_statement=ddl, work_mem=4096 КБ.
Для MySQL: max_connections=100, slow_query_log=1.
Перевизначення: `db_parameters = { max_connections = { value = "150", apply_method = "pending-reboot" } }`.
Кластерні параметри задаються так само через cluster_parameters.

Основні outputs: db_endpoint, db_address, db_identifier, db_port, db_name,
master_user_secret_arn, writer_identifier, ecr_repository_url, eks_cluster_name,
eks_cluster_endpoint, eks_security_group_id, private_subnet_ids, public_subnet_ids.

## Видалення

EKS, NAT, вузли, база й інші ресурси створюють витрати після apply.
Спочатку прибери застосунки й Helm-сервіси, поки EKS і CSI ще працюють:
застосуй конфігурацію з enable_ci_cd=false. Перевір видалення LoadBalancer,
PVC/PV та пов'язаних EBS-томів, створених Kubernetes, до видалення кластера.
Потім виконай destroy AWS-частини з відповідним файлом БД.
ECR має `force_delete=true`: destroy видаляє репозиторій разом з образами після збірок Jenkins.

Бакет і таблицю видаляй останніми. Перед цим зміни основний backend на local
і виконай `terraform init -migrate-state`, щоб повернути state локально.
Лише після цього можна видаляти bootstrap-ресурси; версійований S3-бакет потрібно
попередньо очистити, не втративши потрібні резервні копії.
State, секрети, локальні tfvars, backend.s3.hcl і плани не входять до Git та архіву.
