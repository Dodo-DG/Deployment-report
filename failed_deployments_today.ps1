<#
.SYNOPSIS
    Identifies missing device deployment files for the current date.

.DESCRIPTION
    This script analyses deployment results stored within a "Deployment Summary" 
    directory located in the same path as the script. It identifies missing device 
    numbers for each Department-Room combination based on the text files present.

    The script performs the following steps:

    1. Determines the directory in which the script is running and locates a folder 
       named "Deployment Summary".

    2. Searches all immediate subfolders of "Deployment Summary" and filters them 
       to include only those with names matching the expected format:
       
           DEPARTMENT-ROOMNUMBER-YEAR-MONTH-DAY-TICKETNUMBER
       
       Only folders matching the current system date (YYYY-MM-DD) are processed.

    3. Within each matching folder, the script locates all .txt files that follow 
       the naming convention:
       
           DEPARTMENT-ROOMNUMBER-DEVICENUMBER.txt

    4. The script groups files by Department-Room combination and extracts the 
       device numbers for each group.

    5. For each Department-Room group, the script determines missing device numbers 
       by evaluating the numerical sequence between the lowest and highest device 
       numbers found.

       IMPORTANT:
       The script only evaluates missing numbers within the range defined by the 
       lowest and highest detected device numbers. If the lowest or highest device 
       numbers themselves are missing (i.e., they do not exist as files), they will 
       NOT be identified as missing. Only gaps within the observed range are reported.

    6. A folder named "Failed Deployments" is created in the script directory if it 
       does not already exist.

    7. A timestamped output file is created using the format:
       
           Failures-YYYY-MM-DD-HH-MM.txt

       If the file already exists, it is reused.

    8. All identified missing devices are written to the output file, one per line, 
       using the format:
       
           DEPARTMENT-ROOMNUMBER-DEVICENUMBER.txt
		   
	9. Device Number Safety Limit:
	   To prevent excessive processing or unintended behaviour caused by unusually 
	   large device numbers, the script includes a safety limit ("kill switch") of 
	   10000. When evaluating missing devices for a given Department-Room group, 
	   only device numbers up to and including 10000 are considered. If the highest 
	   detected device number exceeds this limit, any numbers above 10000 are ignored 
	   and a warning is written to the console. This ensures the script remains 
	   performant and avoids processing anomalous or incorrectly named files.

.OUTPUTS
    A text file containing a list of missing device deployments for the current date.

.NOTES
    - The script assumes consistent naming conventions for both folders and files.
    - Device numbers are treated as integers and output as zero-padded three-digit values.
    - Only subfolders matching the current date are processed; historical data is ignored.
#>

# Get the directory the script is running from
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

# Define paths
$deploymentSummaryPath = Join-Path $scriptDir "Deployment Summary"
$failedDeploymentsPath = Join-Path $scriptDir "Failed Deployments"

# Check Deployment Summary folder exists
if (-not (Test-Path $deploymentSummaryPath)) {
    Write-Error "The folder 'Deployment Summary' was not found in $scriptDir"
    exit 1
}

# Get current date parts
$currentDate = Get-Date
$year  = $currentDate.ToString("yyyy")
$month = $currentDate.ToString("MM")
$day   = $currentDate.ToString("dd")

# Regex for matching folder names like DEPARTMENT-ROOMNUMBER-YEAR-MONTH-DAY-TICKETNUMBER
$folderPattern = "^(?<dept>[^-]+)-(?<room>[^-]+)-$year-$month-$day-(?<ticket>.+)$"

# Find matching subfolders for today's date
$matchingFolders = Get-ChildItem -Path $deploymentSummaryPath -Directory | Where-Object {
    $_.Name -match $folderPattern
}

if (-not $matchingFolders) {
    Write-Host "No matching folders found for today's date ($year-$month-$day)."
    exit 0
}

# Regex for matching text files like DEPARTMENT-ROOMNUMBER-DEVICENUMBER.txt
$filePattern = "^(?<dept>[^-]+)-(?<room>[^-]+)-(?<device>\d+)\.txt$"

# Store device numbers by department-room key
$deviceGroups = @{}

foreach ($folder in $matchingFolders) {
    $txtFiles = Get-ChildItem -Path $folder.FullName -File -Filter "*.txt"

    foreach ($file in $txtFiles) {
        if ($file.Name -match $filePattern) {
            $dept = $matches["dept"]
            $room = $matches["room"]
            $device = [int]$matches["device"]

            $key = "$dept-$room"

            if (-not $deviceGroups.ContainsKey($key)) {
                $deviceGroups[$key] = New-Object System.Collections.Generic.List[int]
            }

            if ($device -notin $deviceGroups[$key]) {
                $deviceGroups[$key].Add($device)
            }
        }
    }
}

# Find missing device numbers
$missingDevices = New-Object System.Collections.Generic.List[string]

foreach ($key in $deviceGroups.Keys) {
    $numbers = $deviceGroups[$key] | Sort-Object

    if ($numbers.Count -gt 1) {
        $min = $numbers[0]
        $max = $numbers[-1]

        # Kill switch: do not process device numbers above 10000
        $upperLimit = [Math]::Min($max, 10000)

        for ($i = $min; $i -le $upperLimit; $i++) {
            if ($i -notin $numbers) {
                $missingDevices.Add(("{0}-{1}" -f $key, $i.ToString("000")))
            }
        }

        if ($max -gt 10000) {
            Write-Warning "Skipping device numbers above 10000 for room '$key'. Highest detected device number was $max."
        }
    }
}

# Create Failed Deployments folder if it doesn't exist
if (-not (Test-Path $failedDeploymentsPath)) {
    New-Item -Path $failedDeploymentsPath -ItemType Directory | Out-Null
}

# Create output file name
$outputFileName = "Failures-{0}.txt" -f $currentDate.ToString("yyyy-MM-dd-HH-mm")
$outputFilePath = Join-Path $failedDeploymentsPath $outputFileName

# Create file if it doesn't already exist
if (-not (Test-Path $outputFilePath)) {
    New-Item -Path $outputFilePath -ItemType File | Out-Null
}

# Write missing devices to the file, one per line
$missingDevices | Sort-Object | Set-Content -Path $outputFilePath

Write-Host "Done. Results written to:"
Write-Host $outputFilePath