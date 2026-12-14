# Домашнє завдання 8–9: Jenkins, Argo CD та GitOps

Автор: Панченко Володимир Леонідович.

Проєкт реалізує повний CI/CD для Django: Jenkins збирає Docker-образ за допомогою Kaniko, публікує його в Amazon ECR і оновлює `image.tag` у Helm-чарті іншого Git-репозиторію. Argo CD відстежує гілку `main` цього репозиторію та автоматично оновлює застосунок в EKS. Jenkins і Argo CD встановлюються через Terraform та Helm.

## Схема CI/CD

```text
GitHub: goit_devops, гілка lesson-8-9
  -> Jenkins job django-ci -> Kubernetes Agent (Git + Kaniko)
  -> збірка Project/django/Dockerfile
  -> ECR lesson-5-ecr:<12 символів SHA>-<BUILD_NUMBER>
  -> GitOps: goit-devops-gitops/main, charts/django-app/values.yaml
  -> Argo CD Application django-app (автоматична синхронізація)
  -> EKS lesson-7-eks -> Deployment Django
```

## Наявна інфраструктура

Використано код та інфраструктуру попередніх завдань: VPC, EKS `lesson-7-eks`, ECR `lesson-5-ecr` і backend S3 + DynamoDB у регіоні `us-west-2`. Django використовує наявні PostgreSQL та Secret `postgres` у просторі імен `default`. Наявний Helm-чарт Django містить Deployment, Service, ConfigMap і HPA; Metrics Server залишається його залежністю. Jenkins і Argo CD використовують ці компоненти без повторного встановлення.

## Структура

```text
Project/
  main.tf
  backend.tf
  outputs.tf
  .terraform.lock.hcl
  .gitignore
  README.md
  Jenkinsfile
  screenshots/
  django/
    Dockerfile
    requirements.txt
    manage.py
    playground/
  charts/django-app/          # Вихідний чарт із заняття 7
    Chart.yaml
    values.yaml
    templates/
  modules/
    s3-backend/
    vpc/
    ecr/
    eks/
      eks.tf
      aws_ebs_csi_driver.tf
      variables.tf
      outputs.tf
    jenkins/
      jenkins.tf
      variables.tf
      providers.tf
      values.yaml
      outputs.tf
    argo_cd/
      argo_cd.tf
      variables.tf
      providers.tf
      values.yaml
      outputs.tf
      charts/
        Chart.yaml
        values.yaml
        templates/
          application.yaml
          repository.yaml
```

Робочий чарт для Argo CD розміщено в окремому [GitOps-репозиторії](https://github.com/VolodymyrPanchenko/goit-devops-gitops/tree/main/charts/django-app).

## Застосування Terraform

Потрібні AWS CLI з налаштованими обліковими даними, Terraform, kubectl, Helm та доступ до наявного AWS-проєкту. Команди виконуються по одній у PowerShell із каталогу `Project`:

```powershell
terraform init
terraform fmt -check -recursive
terraform validate
terraform plan -out="lesson-8-9.tfplan"
```

Перед застосуванням підготуйте Secret `jenkins-gitops`, як описано в розділі «Автоматичне налаштування Jenkins через JCasC». Перегляньте план і лише після цього застосуйте його:

```powershell
terraform apply "lesson-8-9.tfplan"
aws eks update-kubeconfig --region us-west-2 --name lesson-7-eks
kubectl get nodes
helm list -n jenkins
helm list -n argocd
```

Backend використовує наявний S3-бакет `goit-lesson-5-tfstate-vp`, ключ `lesson-5/terraform.tfstate` та таблицю блокування `terraform-locks`. Конфігурація продовжує попереднє завдання та використовує його state.

## Jenkins: встановлення та доступ

Додано код модуля `modules/jenkins`: `jenkins.tf`, `variables.tf`, `providers.tf`, `values.yaml`, `outputs.tf`. Провайдери передаються з кореневого `main.tf`; `values.yaml` обробляється через Terraform `templatefile`.

- Jenkins chart `5.15.9` встановлюється у просторі імен `jenkins`, Service — `ClusterIP`.
- Налаштування, завдання та історія Jenkins зберігаються на PVC `8Gi` зі StorageClass `jenkins-gp3`.
- `modules/eks/aws_ebs_csi_driver.tf` додає постачальника OIDC, окрему IAM-роль драйвера та доповнення EBS CSI `v1.69.0-eksbuild.1`, перевірений для поточного EKS `1.37`.
- Агент Kubernetes має мітку `kaniko-git`, стандартний контейнер `jnlp` та контейнери `kaniko` і `git` зі спільним робочим каталогом `/home/jenkins/agent`. Одночасно запускається не більше одного агента.
- Збірка виконується через `/kaniko/executor`, Git-команди — у контейнері `git`. Демон Docker і привілейований режим не потрібні.
- ServiceAccount `jenkins-agent` отримує тимчасові AWS-права через IRSA. Публікацію дозволено лише до існуючого ECR `lesson-5-ecr`; права робочих нод не розширюються.
- Пароль адміністратора генерує Helm-чарт. Ключі доступу AWS і пароль адміністратора у файлах не зберігаються.

Команди доступу після розгортання:

```powershell
terraform output -raw jenkins_port_forward_command
terraform output -raw jenkins_admin_password_command
```

Перша команда виводить команду `port-forward` для запуску в окремому терміналі. Після її запуску Jenkins доступний за `http://localhost:8080`. Друга виводить PowerShell-команду читання та декодування пароля з Kubernetes Secret; її потрібно виконати окремо. Ім'я адміністратора — `admin`.

Jenkins, його інфраструктурні залежності та Argo CD встановлено через Terraform. Налаштування конвеєра й результати наскрізної перевірки наведено нижче.

## Jenkinsfile та GitOps-репозиторій

Другий репозиторій: [goit-devops-gitops](https://github.com/VolodymyrPanchenko/goit-devops-gitops), гілка `main`, чарт `charts/django-app`. Jenkins оновлює `image.tag` у цьому репозиторії. Локальний `Project/charts/django-app` залишається вихідною копією із заняття 7.

### Автоматичне налаштування Jenkins через JCasC

У `modules/jenkins/values.yaml` описано:

- `controller.JCasC.configScripts.github-credentials` — системні облікові дані типу `Username with password`, ID `github-gitops`, scope `GLOBAL`;
- `controller.JCasC.configScripts.pipeline-job` — Job DSL, який створює або оновлює Pipeline job `django-ci`: репозиторій `goit_devops`, гілка `*/lesson-8-9`, Script Path `Project/Jenkinsfile`;
- `controller.additionalPlugins` — плагін `job-dsl`, який забезпечує створення job через JCasC;
- `controller.additionalExistingSecrets` — монтування ключа `token` із Kubernetes Secret `jenkins-gitops` для JCasC.

Після застосування конфігурації credentials і job створюються автоматично; вручну створювати їх в інтерфейсі Jenkins не потрібно. Токен має права `Contents: Read and write` лише для `goit-devops-gitops`. Значення токена не передається у Terraform або Helm values: JCasC читає його з файла Secret під час запуску Jenkins. Запис `$${jenkins-gitops-token}` у Terraform-шаблоні перетворюється на `${jenkins-gitops-token}` для JCasC.

Перед першим застосуванням оновленого Jenkins створіть Secret у просторі імен `jenkins`, який уже існує після попереднього розгортання. Використайте чинний GitHub-токен; вводьте його у прихованому запиті, не вставляйте у команду:

```powershell
$secureToken = Read-Host 'GitHub token для GitOps' -AsSecureString
$tokenPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureToken)
try {
    $token = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($tokenPointer)
    $secret = @{
        apiVersion = 'v1'
        kind = 'Secret'
        metadata = @{ name = 'jenkins-gitops'; namespace = 'jenkins' }
        type = 'Opaque'
        stringData = @{ token = $token }
    } | ConvertTo-Json -Depth 5 -Compress
    $secret | kubectl apply --server-side --field-manager=gitops-bootstrap -f -
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($tokenPointer)
    Remove-Variable token, secret, secureToken -ErrorAction SilentlyContinue
}
```

Secret є зовнішнім вхідним параметром розгортання; його потрібно відновити після видалення простору імен. Потім створіть новий Terraform plan та застосуйте його за інструкцією вище. Старий збережений plan не містить змін JCasC. Повторне застосування JCasC оновлює job `django-ci` з тим самим ім'ям, зберігаючи історію збірок.

Після запуску Jenkins відкрийте автоматично створене завдання й один раз натисніть **Build Now**. Jenkinsfile налаштує перевірку змін SCM кожні п'ять хвилин. Для читання публічного основного репозиторію облікові дані не потрібні; `github-gitops` використовується всередині конвеєра для запису до GitOps-репозиторію.

Етапи `Project/Jenkinsfile`:

- отримання поточного коміту вихідного репозиторію;
- формування тегу `<перші 12 символів SHA>-<BUILD_NUMBER>`;
- збірка за допомогою Kaniko з `Project/django/Dockerfile` та публікація в наявний ECR через IRSA;
- лише після успішної публікації образу — отримання гілки `main` другого репозиторію, оновлення тільки `image.tag`, створення коміту та звичайне відправлення змін без примусового перезапису.

Облікові дані GitHub передаються через `withCredentials` і тимчасовий `GIT_ASKPASS`: URL репозиторію не містить токена, файл askpass містить лише посилання на змінні середовища та видаляється після завершення етапу командної оболонки. Одночасні запуски завдання вимкнено. Якщо відправлення змін конфліктує зі сторонніми змінами, завдання завершується помилкою, не переписуючи історію `main`.

Jenkinsfile пройшов перевірку валідатором Declarative Pipeline та реальний запуск. Jenkins і Argo CD встановлено; підтверджені результати наведено в кінці README.

## Перевірка Jenkins job

1. Відкрийте Jenkins через тунель, увійдіть і перейдіть до завдання `django-ci`.
2. Після застосування JCasC переконайтеся, що job має опис `Django CI/CD managed by JCasC and Job DSL`, а в `Manage Jenkins -> Credentials -> System` є ID `github-gitops`. Натисніть **Build Now**, відкрийте номер нової збірки та **Console Output**.
3. Переконайтеся, що виконано етапи `Checkout source`, `Build and push to ECR` та `Update GitOps main`. У консолі мають бути повідомлення Kaniko `Pushed`, відправлення коміту в `main` та `Finished: SUCCESS`.
4. Скопіюйте тег образу з лога та перевірте його в ECR:

```powershell
$imageTag = Read-Host 'Введіть тег образу з лога Jenkins'
aws ecr describe-images --repository-name lesson-5-ecr --region us-west-2 --image-ids "imageTag=$imageTag"
```

5. Перевірте в [історії GitOps-репозиторію](https://github.com/VolodymyrPanchenko/goit-devops-gitops/commits/main/) коміт `Update Django image to <тег-із-лога>` і значення `image.tag` у `charts/django-app/values.yaml`.
6. Відкрийте Application `django-app` в Argo CD. Після автоматичного оновлення очікуються стани `Synced` і `Healthy`, нова Git-ревізія та той самий тег у Deployment. Команди перевірки наведено в наступному розділі.

## Argo CD: встановлення та Application

Модуль `modules/argo_cd` відповідає структурі навчального матеріалу:

```text
modules/argo_cd/
  argo_cd.tf
  variables.tf
  providers.tf
  values.yaml
  outputs.tf
  charts/
    Chart.yaml
    values.yaml
    templates/
      application.yaml
      repository.yaml
```

У `main.tf` підключено модуль `argo_cd`. Перший Helm-реліз установлює `argo-cd` версії чарта `5.46.4` у простір імен `argocd`. Другий реліз, `argo-cd-apps`, установлює локальний чарт Applications після першого через `depends_on`.

Як у навчальному матеріалі, інтерфейс Argo CD використовує Service типу `LoadBalancer` з HTTPS-портом `443`. Підтримуваний параметр цієї версії чарта — `server.service.servicePortHttps`. Фактичне ім'я сервісу за стандартними шаблонами — `argo-cd-argocd-server`.

Application `django-app` має такі параметри:

| Параметр | Значення |
| --- | --- |
| Репозиторій | `https://github.com/VolodymyrPanchenko/goit-devops-gitops.git` |
| Гілка | `main` |
| Шлях до чарта | `charts/django-app` |
| Файл значень | `values.yaml` |
| Ім'я Helm-релізу застосунку | `django-app` |
| Цільовий кластер | `https://kubernetes.default.svc` |
| Простір імен застосунку | `default` |
| Автоматична синхронізація | увімкнена |
| `prune` / `selfHeal` | `true` / `true` |

Ім'я Application, ім'я релізу та простір імен узгоджені з наявним Django, щоб використовувати ті самі об'єкти Kubernetes. PostgreSQL, його Secret та Metrics Server залишаються наявними залежностями поза цим Application. Значення `image.tag` береться з GitOps-репозиторію без перевизначення в Argo CD.

Шаблон `repository.yaml` створює конфігураційний Secret для публічного Git-репозиторію без логіна або токена. Перевірка TLS увімкнена (`insecure: 'false'`); Git LFS не використовується. Токен із правом запису потрібен Jenkins, а не Argo CD.

Локальні перевірки з каталогу `Project`:

```powershell
terraform fmt -check -recursive
terraform validate
helm lint ./modules/argo_cd/charts --strict --values ./modules/argo_cd/values.yaml
helm template argo-cd-apps ./modules/argo_cd/charts --namespace argocd --values ./modules/argo_cd/values.yaml
```

Доступ до Argo CD після застосування Terraform:

```powershell
terraform output -raw argo_cd_load_balancer_hostname_command
terraform output -raw argo_cd_admin_password_command
```

Ці outputs виводять команди; виконайте їх окремо в PowerShell з контекстом `lesson-7-eks`. Перша команда поверне зовнішнє DNS-ім'я балансувальника. Відкрийте `https://<DNS-ім'я>` та ввійдіть як `admin`, використовуючи початковий пароль з другої команди. Пароль не записується у файли проєкту.

Перевірка після розгортання:

```powershell
kubectl get pods,svc -n argocd
kubectl get applications.argoproj.io django-app -n argocd
kubectl get applications.argoproj.io django-app -n argocd -o jsonpath='{.status.sync.status}'
kubectl get applications.argoproj.io django-app -n argocd -o jsonpath='{.status.health.status}'
kubectl get deployment django-app -n default -o jsonpath='{.spec.template.spec.containers[0].image}'
```

Очікувані стани — `Synced` та `Healthy`. Успішне завершення Helm-релізів саме по собі не підтверджує ці стани Application. Після передачі Django під керування Argo CD не виконуйте для нього окремі `helm upgrade` або `helm uninstall`: подальші зміни надходять через Git.

Terraform-конфігурацію застосовано. Наскрізну перевірку Jenkins → ECR → Git → Argo CD → EKS виконано 13 грудня 2026 року; докази наведено нижче.

## Підтверджена наскрізна перевірка — 13 грудня 2026 року

Наведені нижче докази отримано до додавання автоматичного створення credentials і job через JCasC. Оновлену конфігурацію JCasC потрібно застосувати й перевірити окремо; ці скриншоти не підтверджують її застосування.

Jenkins успішно виконав усі три етапи завдання `django-ci`, а Argo CD автоматично застосував новий образ без ручного запуску синхронізації. Нижче наведено результати збірки №5, зафіксовані на скриншотах 13 грудня 2026 року; це збережені докази перевірки, а не поточний стан кластера.

| Перевірка | Підтверджений результат |
| --- | --- |
| Jenkins | Збірка №5, `SUCCESS`, запуск після зміни SCM |
| Вихідний коміт | `0cc0e4c1d55acb9673422a65661e9d106ee463fc`, гілка `lesson-8-9` |
| Тег ECR | `0cc0e4c1d55a-5` у `lesson-5-ecr` |
| Digest образу | `sha256:c568644ee9e39be6f4c8848194c9fdea5c46c470c1709e49aaacc07760198576` |
| GitOps | Коміт [`f81f8f1`](https://github.com/VolodymyrPanchenko/goit-devops-gitops/commit/f81f8f1) від `Jenkins` у `main` |
| Повідомлення коміту | `Update Django image to 0cc0e4c1d55a-5` |
| Argo CD | `Synced`, `Healthy`, ревізія `f81f8f1` |
| Deployment Django | Образ із тегом `0cc0e4c1d55a-5`, дві оновлені та дві готові репліки |

### Скриншоти перевірки

Докази збережено в [каталозі screenshots](screenshots/). Вони доступні в GitHub без локального тунелю до Jenkins:

- [Успішна збірка Jenkins №5](screenshots/jenkins-build-5-success.jpg) — статус `SUCCESS` і вихідний коміт.
- [Публікація образу Kaniko в ECR](screenshots/jenkins-build-5-kaniko.jpg) — тег `0cc0e4c1d55a-5` та digest образу.
- [Оновлення GitOps і завершення конвеєра](screenshots/jenkins-build-5-console.jpg) — коміт `f81f8f1`, відправлення в `main` і `Finished: SUCCESS`.
- [Argo CD після автоматичної синхронізації](screenshots/argo-cd-healthy.jpg) — стани `Synced` і `Healthy` для `django-app`.

Якщо порт `8080` зайнятий локальним Jenkins, для Jenkins в EKS використовуйте окремий порт:

```powershell
kubectl --context arn:aws:eks:us-west-2:120569629086:cluster/lesson-7-eks -n jenkins port-forward svc/jenkins 8081:8080
```

Тоді відкрийте `http://127.0.0.1:8081/`. Термінал із тунелем має залишатися відкритим.
