param(
    [parameter(Mandatory=$false)]
    [string] $ResourceGroupName = "<PRODUCT_NAME>-<CLIENT_NAME_LOWER>-rg",

    [parameter(Mandatory=$false)]
    [string] $EndpointServer = "asazure://<LOCATION>.asazure.windows.net/<PRODUCT_NAME><CLIENT_NAME_LOWER>",

    [Parameter(Mandatory=$false)]
    [String] $DataSourceName = "<DATA_SOURCE_NAME>",

    [Parameter(Mandatory=$false)]
    [String] $DatabaseName = "<PRODUCT_NAME> <CLIENT_NAME>",

    [parameter(Mandatory=$false, HelpMessage="E.g.: fInfoProcessoMensal")]
    [String] $LargeVolumeTable = "<LARGE_VOLUME_TABLE>",

    [parameter(Mandatory=$false, HelpMessage="It's where of query. E.g.: idanomesreferencia")]
    [String] $ColumnToSplit = "<COLUMN_TO_SPLIT>",

    [parameter(Mandatory=$false)]
    [string] $ServerName = "<PRODUCT_NAME><CLIENT_NAME_LOWER>",

    [Parameter(Mandatory=$false)]
    [String] $NameUser = "application_user",

    [Parameter(Mandatory=$false, HelpMessage="Append accumulates the data. Range is the same as Append and does another function which is to delete the last month. Every keep a range (TotalMonth)")]
    [ValidateSet("append", "range")]
    [String] $ProcessingType = "append",

    [parameter(Mandatory=$false, HelpMessage="Number of monthly partitions kept when ProcessingType is range")]
    [int16] $TotalMonth = "<TOTAL_MONTH>",

    [parameter(Mandatory=$false)]
    [string] $AutomationAccountName = "<PRODUCT_NAME>-<CLIENT_NAME_LOWER>-autoacc",

    [parameter(Mandatory=$false)]
    [string] $RunbookNameEmail = "<PRODUCT_NAME>-<CLIENT_NAME_LOWER>-send-email-runbook"
)

#******************************************************************************
# Dates
#******************************************************************************
# Partition of the last closed month
[string] $Date = (Get-Date).AddMonths(-1).ToString('yyyyMM')
# Oldest partition outside the retention window (keeps the last $TotalMonth months)
[string] $DateToDelete = (Get-Date).AddMonths(-($TotalMonth + 1)).ToString('yyyyMM')

#******************************************************************************
# Query TMSL
#******************************************************************************
[string] $PartitionName = "$($LargeVolumeTable)_$($Date)"
[string] $PartitionNameToDelete = "$($LargeVolumeTable)_$($DateToDelete)"

$CreatePartition = @"
{
  "createOrReplace": {
    "object": {
      "database": "$DatabaseName",
      "table": "$LargeVolumeTable",
      "partition": "$PartitionName"
    },
    "partition": {
      "name": "$PartitionName",
      "source": {
        "type": "query",
        "query": "SELECT * FROM \"$LargeVolumeTable\" WHERE $ColumnToSplit = $Date",
        "dataSource": "$DataSourceName"
      },
      "annotations": [
        {
          "name": "QueryEditorSerialization",
          "value": "<?xml version=\"1.0\" encoding=\"UTF-16\"?><Gemini xmlns=\"QueryEditorSerialization\"><AnnotationContent><![CDATA[<RSQueryCommandText>SELECT * FROM \"$LargeVolumeTable\" WHERE $ColumnToSplit = $Date</RSQueryCommandText><RSQueryCommandType>Text</RSQueryCommandType><RSQueryDesignState></RSQueryDesignState>]]></AnnotationContent></Gemini>"
        }
      ]
    }
  }
}
"@ | ConvertFrom-Json

$DeletePartition = @"
{
  "delete": {
    "object": {
      "database": "$DatabaseName",
      "table": "$LargeVolumeTable",
      "partition": "$PartitionNameToDelete"
    }
  }
}
"@ | ConvertFrom-Json

#******************************************************************************
# Runbook logs
#******************************************************************************
$ErrorActionPreference = "Stop"
filter timestamp {"[$(Get-Date -Format G)]: $_"}
Write-Output "Script started with UTC zone." | timestamp

Write-Output "PARAMETERS: `
                        ResourceGroupName: $ResourceGroupName `
                        EndpointServer: $EndpointServer `
                        ServerName: $ServerName `
                        DataSourceName: $DataSourceName `
                        DatabaseName: $DatabaseName `
                        LargeVolumeTable: $LargeVolumeTable `
                        ProcessingType: $ProcessingType `
                        PartitionName: $PartitionName `
                        NameUser: $NameUser `
                        AutomationAccountName: $AutomationAccountName `
                        RunbookNameEmail: $RunbookNameEmail `
                        TotalMonth: $TotalMonth `
                        Date: $Date `
                        DateToDelete: $DateToDelete" | timestamp

#******************************************************************************
# Logging into Azure
#******************************************************************************
Write-Output "Logging in to Azure..." | timestamp

try {
    # Ensures you do not inherit an AzContext in your runbook
    Disable-AzContextAutosave -Scope Process | Out-Null

    # Log in with the system-assigned managed identity of the Automation Account
    Connect-AzAccount -Identity | Out-Null
} catch {
    Write-Output "Logging FAILED !" | timestamp
    Write-Output $_.Exception
    throw $_.Exception
}

#******************************************************************************
# Get credentials Azure
#******************************************************************************
Write-Output "Get credentials Azure..." | timestamp

$userCredential = Get-AutomationPSCredential -Name $NameUser
$cred = New-Object -TypeName System.Management.Automation.PSCredential `
                       -ArgumentList $userCredential.UserName,
                                     $userCredential.Password

#******************************************************************************
# Azure Analysis Service
#******************************************************************************
try {
    # Get the server status
    $asServer = Get-AzAnalysisServicesServer -ResourceGroupName $ResourceGroupName `
                                            -Name $ServerName
    Write-Output "Resuming..." | timestamp
    $asServer | Resume-AzAnalysisServicesServer -Verbose

    # Create partition
    Write-Output "Executing query: CreatePartition" | timestamp
    Invoke-ASCmd `
        -Database $DatabaseName `
        -Server $EndpointServer `
        -Credential $cred `
        -Query ($CreatePartition | ConvertTo-Json -Depth 25)

    Write-Output "Processing : $PartitionName" | timestamp
    Invoke-ProcessPartition `
        -Server $EndpointServer `
        -Credential $cred `
        -Database $DatabaseName `
        -TableName $LargeVolumeTable `
        -PartitionName $PartitionName `
        -RefreshType "Full"

    # Defragment
    Write-Output "Defragmenting" | timestamp
    Invoke-ProcessASDatabase `
        -DatabaseName $DatabaseName `
        -Server $EndpointServer `
        -Credential $cred `
        -RefreshType "Defragment"

    if($ProcessingType -eq "range") {
        # Delete partition
        Write-Output "Executing query: $DeletePartition" | timestamp
        Invoke-ASCmd `
            -Server $EndpointServer `
            -Credential $cred `
            -Database $DatabaseName `
            -Query ($DeletePartition | ConvertTo-Json -Depth 25)
    }

} catch {
    Write-Output "FAILED !" | timestamp
    Write-Output $ResourceGroupName
    Write-Output $ServerName
    Write-Output "$($_.Exception.Message)"

    # Send email
    Start-AzAutomationRunbook `
        -AutomationAccountName $AutomationAccountName `
        -Name $RunbookNameEmail `
        -ResourceGroupName $ResourceGroupName

    throw $_.Exception

} finally {
    Write-Output "Pausing services..." | timestamp
    $asServer | Suspend-AzAnalysisServicesServer -Verbose

    Write-Output "--- Script finished ---" | timestamp
}
