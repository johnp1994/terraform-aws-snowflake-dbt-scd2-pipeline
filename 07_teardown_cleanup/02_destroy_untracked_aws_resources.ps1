# Safely tear down manually created / untracked dea-batch-scd2 AWS resources in dependency order
# (Use `terraform destroy` inside 01_infrastructure_terraform/ when resources are managed by Terraform state.)
param(
    [string]$Region = "us-east-2"
)

Write-Host "Checking AWS identity..." -ForegroundColor Cyan
aws sts get-caller-identity
if ($LASTEXITCODE -ne 0) {
    Write-Host "AWS credentials are invalid/expired. Run 'aws configure' first." -ForegroundColor Red
    exit 1
}

$confirm = Read-Host "Type YES to permanently delete all 'dea-batch-scd2' resources in $Region"
if ($confirm -ne "YES") {
    Write-Host "Cancelled." -ForegroundColor Yellow
    exit 0
}

# 1. AWS Glue (Triggers -> Workflows -> Jobs -> Connections)
Write-Host "`n[1/5] Deleting AWS Glue resources (triggers, workflows, jobs, connections)..." -ForegroundColor Cyan

$triggers = aws glue list-triggers --region $Region --query "TriggerNames[?contains(@, 'dea-batch-scd2')]" --output json | ConvertFrom-Json
foreach ($t in @($triggers)) {
    if ($t) {
        Write-Host "  Deleting Glue trigger: $t"
        aws glue delete-trigger --region $Region --name $t | Out-Null
    }
}

$workflows = aws glue list-workflows --region $Region --query "Workflows[?contains(@, 'dea-batch-scd2')]" --output json | ConvertFrom-Json
foreach ($w in @($workflows)) {
    if ($w) {
        Write-Host "  Deleting Glue workflow: $w"
        aws glue delete-workflow --region $Region --name $w | Out-Null
    }
}

$jobs = aws glue list-jobs --region $Region --query "JobNames[?contains(@, 'dea-batch-scd2')]" --output json | ConvertFrom-Json
foreach ($j in @($jobs)) {
    if ($j) {
        Write-Host "  Deleting Glue job: $j"
        aws glue delete-job --region $Region --job-name $j | Out-Null
    }
}

$conns = aws glue get-connections --region $Region --query "ConnectionList[?contains(Name, 'dea-batch-scd2')].Name" --output json | ConvertFrom-Json
foreach ($c in @($conns)) {
    if ($c) {
        Write-Host "  Deleting Glue connection: $c"
        aws glue delete-connection --region $Region --connection-name $c | Out-Null
    }
}

# 2. Amazon RDS (Instance -> wait -> DB Subnet Group)
Write-Host "`n[2/5] Deleting RDS MySQL instance 'dea-batch-scd2' (skipping final snapshot)..." -ForegroundColor Cyan
aws rds delete-db-instance --region $Region --db-instance-identifier "dea-batch-scd2" --skip-final-snapshot --delete-automated-backups 2>$null
if ($LASTEXITCODE -eq 0) {
    Write-Host "Waiting for RDS instance to finish deleting (takes ~3-5 mins)..." -ForegroundColor Yellow
    aws rds wait db-instance-deleted --region $Region --db-instance-identifier "dea-batch-scd2"
}
aws rds delete-db-subnet-group --region $Region --db-subnet-group-name "dea-batch-scd2-db-subnet-group" 2>$null

# 3. Amazon S3 (Empty objects + versions -> Delete buckets)
Write-Host "`n[3/5] Emptying and deleting S3 buckets matching 'dea-batch-scd2'..." -ForegroundColor Cyan
$buckets = aws s3api list-buckets --query "Buckets[?contains(Name, 'dea-batch-scd2')].Name" --output text
if ($buckets) {
    foreach ($b in ($buckets -split "\s+")) {
        if (-not $b) { continue }
        Write-Host "  Emptying $b (including versions)..."
        aws s3 rm "s3://$b" --recursive 2>$null
        $versionsJson = aws s3api list-object-versions --bucket $b --output json | ConvertFrom-Json
        foreach ($v in @($versionsJson.Versions) + @($versionsJson.DeleteMarkers)) {
            if ($v -and $v.Key -and $v.VersionId) {
                aws s3api delete-object --bucket $b --key $v.Key --version-id $v.VersionId | Out-Null
            }
        }
        aws s3api delete-bucket --bucket $b --region $Region
    }
}

# 4. IAM Roles (Detach managed policies + delete inline policies -> Delete roles)
Write-Host "`n[4/5] Deleting project IAM roles..." -ForegroundColor Cyan
$roles = aws iam list-roles --query "Roles[?contains(RoleName, 'dea-batch-scd2')].RoleName" --output json | ConvertFrom-Json
foreach ($role in @($roles)) {
    if (-not $role) { continue }
    Write-Host "  Deleting IAM role: $role"
    $managed = aws iam list-attached-role-policies --role-name $role --query "AttachedPolicies[].PolicyArn" --output json | ConvertFrom-Json
    foreach ($arn in @($managed)) {
        if ($arn) { aws iam detach-role-policy --role-name $role --policy-arn $arn }
    }
    $inline = aws iam list-role-policies --role-name $role --query "PolicyNames[]" --output json | ConvertFrom-Json
    foreach ($p in @($inline)) {
        if ($p) { aws iam delete-role-policy --role-name $role --policy-name $p }
    }
    aws iam delete-role --role-name $role
}

# 5. VPC Networking (Endpoints -> Subnets -> Route Tables -> IGW -> SGs -> VPC)
Write-Host "`n[5/5] Deleting VPC networking objects..." -ForegroundColor Cyan
$vpcIds = aws ec2 describe-vpcs --region $Region --filters "Name=tag:Name,Values=*dea-batch-scd2*" --query "Vpcs[].VpcId" --output text
if ($vpcIds) {
    foreach ($vpcId in ($vpcIds -split "\s+")) {
        if (-not $vpcId) { continue }
        Write-Host "  Cleaning up VPC $vpcId..."

        $vpceIds = aws ec2 describe-vpc-endpoints --region $Region --filters "Name=vpc-id,Values=$vpcId" --query "VpcEndpoints[].VpcEndpointId" --output text
        if ($vpceIds) { aws ec2 delete-vpc-endpoints --region $Region --vpc-endpoint-ids ($vpceIds -split "\s+") | Out-Null }

        $igwIds = aws ec2 describe-internet-gateways --region $Region --filters "Name=attachment.vpc-id,Values=$vpcId" --query "InternetGateways[].InternetGatewayId" --output text
        foreach ($igw in ($igwIds -split "\s+")) {
            if ($igw) {
                aws ec2 detach-internet-gateway --region $Region --internet-gateway-id $igw --vpc-id $vpcId
                aws ec2 delete-internet-gateway --region $Region --internet-gateway-id $igw
            }
        }

        $rtJson = aws ec2 describe-route-tables --region $Region --filters "Name=vpc-id,Values=$vpcId" --output json | ConvertFrom-Json
        foreach ($rt in $rtJson.RouteTables) {
            $isMain = ($rt.Associations | Where-Object { $_.Main -eq $true }).Count -gt 0
            if (-not $isMain) {
                foreach ($assoc in $rt.Associations) {
                    if ($assoc.RouteTableAssociationId) {
                        aws ec2 disassociate-route-table --region $Region --association-id $assoc.RouteTableAssociationId
                    }
                }
                aws ec2 delete-route-table --region $Region --route-table-id $rt.RouteTableId
            }
        }

        $subnetIds = aws ec2 describe-subnets --region $Region --filters "Name=vpc-id,Values=$vpcId" --query "Subnets[].SubnetId" --output text
        foreach ($sub in ($subnetIds -split "\s+")) {
            if ($sub) { aws ec2 delete-subnet --region $Region --subnet-id $sub }
        }

        $sgJson = aws ec2 describe-security-groups --region $Region --filters "Name=vpc-id,Values=$vpcId" --output json | ConvertFrom-Json
        foreach ($sg in $sgJson.SecurityGroups) {
            if ($sg.GroupName -ne "default") {
                aws ec2 delete-security-group --region $Region --group-id $sg.GroupId 2>$null
            }
        }

        aws ec2 delete-vpc --region $Region --vpc-id $vpcId
    }
}

Write-Host "`nTeardown complete! Re-run .\01_audit_live_aws_resources.ps1 to verify everything is gone." -ForegroundColor Green
