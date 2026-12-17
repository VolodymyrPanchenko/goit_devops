param(
    [string]$Region = 'us-west-2'
)

$ErrorActionPreference = 'Stop'
$secretArn = terraform output -raw master_user_secret_arn
if ($LASTEXITCODE -ne 0) { throw 'Cannot read the database secret ARN from Terraform outputs.' }
$clusterName = terraform output -raw eks_cluster_name
if ($LASTEXITCODE -ne 0) { throw 'Cannot read the EKS cluster name from Terraform outputs.' }
aws eks update-kubeconfig --name $clusterName --region $Region
if ($LASTEXITCODE -ne 0) { throw 'Cannot configure the EKS context.' }
$context = kubectl config current-context
if ($LASTEXITCODE -ne 0) { throw 'Cannot determine the EKS context.' }
$dbSecret = aws secretsmanager get-secret-value --secret-id $secretArn --region $Region --query SecretString --output text | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw 'Cannot read the RDS-managed secret.' }
try {
    @{
        apiVersion = 'v1'
        kind = 'Secret'
        metadata = @{ name = 'django-db'; namespace = 'default' }
        type = 'Opaque'
        stringData = @{ password = $dbSecret.password }
    } | ConvertTo-Json -Depth 5 | kubectl --context $context apply --server-side --field-manager=db-secret-sync -f -
    if ($LASTEXITCODE -ne 0) { throw 'Cannot update the Kubernetes database secret.' }
}
finally {
    $dbSecret = $null
}
