# Django Helm chart

This chart deploys the lesson-4 Django application from ECR, exposes port 8000 through a LoadBalancer on port 80, and scales from 2 to 6 replicas at 70% CPU utilization. CPU requests are set to 100m per pod. Metrics Server must be available in the cluster for HPA to work.

`config` in `values.yaml` becomes a ConfigMap and is loaded with `envFrom`. The PostgreSQL password is read from the existing `postgres` Secret, key `postgres-password`, in the release namespace. PostgreSQL must already be running there with database and user `django`.

`ALLOWED_HOSTS: "*"` is used for this homework's generated LoadBalancer hostname. Set an explicit hostname when using a fixed domain. The Django settings file must read `ALLOWED_HOSTS` from the environment, so rebuild the image before deploying this chart. Version 1.1 contains that source change; the previously uploaded 1.0 image does not.

Run these commands in PowerShell from the `lesson-7` directory:

```powershell
$image = '120569629086.dkr.ecr.us-west-2.amazonaws.com/lesson-5-ecr:1.1'
docker build -t $image ./django
aws ecr get-login-password --region us-west-2 | docker login --username AWS --password-stdin 120569629086.dkr.ecr.us-west-2.amazonaws.com
docker push $image

helm lint ./charts/django-app --strict
helm template django-app ./charts/django-app
helm upgrade --install django-app ./charts/django-app --namespace default --wait --timeout 5m
kubectl exec deployment/django-app -- python manage.py migrate --noinput
kubectl get pods,svc,hpa
kubectl top pods
helm test django-app --logs
```

Check each command succeeds before running the next one. The Helm commands require `helm.exe` in PATH; it is installed locally at `C:\ProgramData\chocolatey\bin\helm.exe`.

Open `http://<LoadBalancer hostname>/admin/login/`. There is no application route at `/`. To create an administrator account, run `kubectl exec -it deployment/django-app -- python manage.py createsuperuser`.

The chart does not install PostgreSQL or Metrics Server. If HPA reports CPU as `<unknown>`, check `kubectl get apiservice v1beta1.metrics.k8s.io` and `kubectl top pods` before testing autoscaling.
