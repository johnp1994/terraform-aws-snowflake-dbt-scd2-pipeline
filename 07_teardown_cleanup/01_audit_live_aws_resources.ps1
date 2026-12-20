# Audit all live dea-batch-scd2 project resources in your active AWS CLI account/region
param(
    [string]$Region = "us-east-2"
)

Write-Host "=== 1. Active AWS Identity ===" -ForegroundColor Cyan
aws sts get-caller-identity
if ($LASTEXITCODE -ne 0) {
    Write-Host "AWS credentials are invalid/expired. Run 'aws configure' (or 'aws sso login') first." -ForegroundColor Red
    exit 1
}

Write-Host "`n=== 2. AWS Glue (Workflows, Triggers, Jobs, Connections) ===" -ForegroundColor Cyan
aws glue list-workflows --region $Region --query "Workflows[?contains(@, 'dea-batch-scd2')]" --output table
aws glue list-triggers --region $Region --query "TriggerNames[?contains(@, 'dea-batch-scd2')]" --output table
aws glue list-jobs --region $Region --query "JobNames[?contains(@, 'dea-batch-scd2')]" --output table
aws glue get-connections --region $Region --query "ConnectionList[?contains(Name, 'dea-batch-scd2')].[Name,ConnectionType]" --output table

Write-Host "`n=== 3. Amazon RDS (Instances & DB Subnet Groups) ===" -ForegroundColor Cyan
aws rds describe-db-instances --region $Region --query "DBInstances[?contains(DBInstanceIdentifier, 'dea-batch-scd2')].[DBInstanceIdentifier,DBInstanceStatus,DBInstanceClass,Endpoint.Address]" --output table
aws rds describe-db-subnet-groups --region $Region --query "DBSubnetGroups[?contains(DBSubnetGroupName, 'dea-batch-scd2')].[DBSubnetGroupName,VpcId]" --output table

Write-Host "`n=== 4. Amazon S3 Buckets ===" -ForegroundColor Cyan
aws s3api list-buckets --query "Buckets[?contains(Name, 'dea-batch-scd2')].[Name,CreationDate]" --output table

Write-Host "`n=== 5. IAM Roles ===" -ForegroundColor Cyan
aws iam list-roles --query "Roles[?contains(RoleName, 'dea-batch-scd2')].[RoleName,Arn]" --output table

Write-Host "`n=== 6. VPC, Endpoints & Security Groups ===" -ForegroundColor Cyan
aws ec2 describe-vpcs --region $Region --filters "Name=tag:Name,Values=*dea-batch-scd2*" --query "Vpcs[].[VpcId,CidrBlock,Tags[?Key=='Name'].Value|[0]]" --output table
aws ec2 describe-vpc-endpoints --region $Region --filters "Name=tag:Name,Values=*dea-batch-scd2*" --query "VpcEndpoints[].[VpcEndpointId,ServiceName,State]" --output table
aws ec2 describe-security-groups --region $Region --filters "Name=group-name,Values=*dea-batch-scd2*" --query "SecurityGroups[].[GroupId,GroupName,VpcId]" --output table
