<#
.SYNOPSIS
    Imports selected Qualys/Internal CSV files into separate worksheets, creates comparison,
    stats tables, and stats charts. The CSV files can be browsed to or downloaded from Qualys.
.DESCRIPTION
    - Shows a single window. Each of the current month and prior month CSV rows has a text box, a Browse button, and a From Qualys button.
    - The output XLSX file name and path are chosen in the same window.
    - The default output name is Results_<launch date of the current CSV>-<date and time the script was run>.xlsx, for example
      Results_20261104-20261207_1903.xlsx. The launch date follows the "UTC dates" box (local date or UTC date); the run time is local time.
      The name updates when a current CSV is typed, browsed to, or downloaded, until the output name is edited by hand. Until a current CSV is
      checked it shows "undated" in place of the date. Clicking Create Workbook with the default name fills in the date first.
    - Current month CSV defaults to the newest CSV in the starting directory.
    - Prior month CSV defaults to the next-oldest CSV in the same folder as the current CSV, and is re-suggested when the current CSV changes unless the prior CSV was chosen manually.
    - Nothing is checked when the window first opens. The default file names are filled in as text only.
    - File status: when a CSV is typed, browsed to, or downloaded from Qualys, the text box turns green and a green check mark appears under it
      with the file size, the scan launch date/time and where it came from, and the network type. A missing file is shown in red.
    - Scan launch date/time (not the file creation date) is used to check that the prior month CSV is older than the current month CSV, and to name the worksheets (yyyyMMdd).
      The launch date/time is taken, in this order, from: the Qualys scan list (files downloaded by this script, even if the file was moved), a launch or start line in
      the CSV header, or the earliest "Start time" in the Host Scan Time results. The Host Scan Time source is a little after the real launch, so it is marked approximate;
      when the workbook is built it is worked out from every row, not only the start of the file. A date that is not plausible (before 2000 or more than two days ahead)
      is ignored. The two files are always compared on the same basis: launch times if both have one, otherwise the file creation dates of both (labeled less reliable).
      Two files from the same Qualys scan are reported. Launch dates less than 7 or more than 100 days apart are noted in the console. If both scans were launched on the same
      day, the worksheet names include the time (yyyyMMdd_HHmm).
    - Time zones: every launch time is stored and compared as an exact UTC instant (Qualys reports UTC), so the order check does not depend on the
      computer's time zone or daylight saving time. Only the DATE in names depends on the "UTC dates" box next to the Output XLSX row (remembered):
      unticked, worksheet names and downloaded file names use the local date; ticked, they use the UTC date. For a scan launched near midnight the
      two differ, and every place that shows a launch time adds the other date, for example "2026-10-02 21:30 (UTC date 2026-10-03)".
      A date and time in a CSV header that gives no time zone is read as UTC (and says so). A launch time taken from the first host start is a little
      after the real launch; if it falls in the first hour after midnight, a note says the real launch may have been the day before.
    - Internal / external detection: each CSV's IP addresses are classified. Private addresses (10.x, 172.16-31.x, 192.168.x, 169.254.x, 127.x, 100.64-127.x, and
      IPv6 fc00::/7, fe80::/10 and ::1) are internal; other addresses are external. A file is Internal, External, or Mixed. If the two files differ, an orange
      warning appears in the window, and a confirmation is required (with a choice to go back) before the workbook is built.
    - Qualys download (From Qualys button):
        * Uses the Qualys sign-in section of the window (platform, user name, password). Basic authentication over HTTPS only. The password is never saved;
          the platform, user name, days of history, CSV source, UTC dates choice, and report template are remembered in %APPDATA%\CompareQualysCSVs\settings.json.
          The launch date/time of each downloaded CSV is remembered in %APPDATA%\CompareQualysCSVs\launch-times.json.
        * Security: the platform address is parsed as a real URL (user@host tricks are refused), must be https, and must be a known Qualys cloud address
          or be confirmed once per session; TLS 1.2 or newer with certificate revocation checking is used; redirects are never followed, so the credentials
          are never sent to another address; Qualys XML is read with DTD processing off; responses held in memory and unzipped HTML reports are size limited.
        * Opens a picker that lists finished scans (with a title filter) and downloads one scan in one or more formats: HTML, XML, CSV, and PDF.
          HTML, XML, and CSV are selected by default. All files go into the same folder.
        * A green check shows the selected scan, and a green line lists any of the files that already exist in the folder.
        * The picker also warns, before downloading, if the selected scan is the same scan as, or on the wrong side of, the file already chosen for the other month.
        * The file name defaults to part of the scan title plus the scan launch date (for example October External_20261002). The extension is added per format:
          .csv, .xml, .pdf, and _html (an HTML report is a ZIP file; it can be unzipped into a folder named _html, which is the default).
          A preview line shows exactly which files will be created. Edit the name to rename all of them, or use the Use scan title button to restore it.
        * CSV comes from the scan results download by default (same data as Download > CSV on the scan in Qualys; API: action=fetch, mode=extended,
          output_format=csv_extended). It needs no report template and no Report Share. The Qualys scan results download does not support HTML, XML, or PDF.
        * HTML, XML, and PDF (and CSV, when the report-from-template source is chosen) are generated by Qualys from a scan report template, so a template
          and Report Share are needed. All requested reports are launched together so Qualys builds them at the same time; each is then waited for and downloaded.
        * One format failing does not stop the others. The failures are listed with the full Qualys details; the other files are kept.
        * Downloads are streamed to disk, so large files are supported. Shows live status (waiting for Qualys, MB downloaded, speed, elapsed time),
          keeps a timestamped log, and can be stopped at any time. Only a stalled connection (no data for 3 minutes) times out.
          A dropped or incomplete transfer is retried automatically, and a report is never launched twice. A disk write error is reported as such and is not retried.
        * Every file is checked before it is kept: CSV must have the IP,DNS header; XML must be complete; PDF must have a PDF header and end marker;
          HTML must be a readable ZIP (or an HTML page). A Qualys error answer is shown instead of being saved as the file.
        * Error messages include the full Qualys status: report ID, scan reference, template ID, format, final state, Qualys message, and the raw status text.
        * Sets each file's creation and last-write time to the scan launch time (used only for the default newest / next-oldest file suggestions).
        * Waits and retries when Qualys reports an API limit (HTTP 409).
    - Validates all entries before processing starts (files exist, are .csv/.xlsx, are different, output can be written to, path lengths, reserved names).
    - Confirms each CSV contains the expected IP,DNS header line (quotes optional) and, if not, shows the first lines of the file in the window instead of failing later.
    - Warns, and asks the user to confirm, if the column names at the positions the script reads (IP, DNS, QID, Title, Type, Severity, Port, Threat, Category) do not match or the two files have a different number of columns.
    - Reads both CSV files before Excel is started, prints a summary of each (columns, data rows, rows by Type, launch, network), and asks the user to confirm if a file has no data rows,
      the files have a different number of columns, the files have no rows in common, the prior month is not older than the current month, or one file is internal and the other external.
      Answering No returns to the window.
    - Imports CSV data beginning at the first line that starts with IP,DNS (quotes optional).
    - Removes trailing non-data rows (such as a report footer) from the end of each CSV. A row is a data row when column A is an IP address and column F is a numeric QID. If the file ends with a data row, nothing is removed.
    - Names the CSV worksheets after the scan launch date (yyyyMMdd, for example 20261002).
    - Creates a Changes worksheet (it was called Comparison) showing rows that do not exist in both imports, using all data rows from both files.
      Rows that are only in the current month are red (new); rows that are only in the prior month are green (resolved).
    - Creates an Unchanged worksheet, right after Changes, showing the rows that are in both months (same IP, QID, Type, Severity, and Port), each listed once
      as it appears in the current month. The names of the two worksheets are set by $Script:ChangesSheetName and $Script:UnchangedSheetName.
    - Leaves Ig Type rows out of the Changes and Unchanged worksheets before they are written. If only Ig rows differ, the Changes sheet shows "No differences found (excluding Ig rows)".
    - Formats Changes and Unchanged columns with AutoFit for A, B, C, E, F, G, and I; D = 50; H = 100.
    - The imported CSV worksheets do not wrap text, and each column is fitted to its content (up to 100 characters wide, with room for the filter button), so values
      such as IP addresses are never cut off. Every row stays 15 points high.
    - Creates Stats tables and Stats charts based on Vuln and Practice rows. A message is shown instead of empty tables and charts when the current CSV has no Vuln or Practice rows.
    - Stats tables show position changes compared to the prior CSV.
    - Positions are shown like the Type Severity worksheet: the position, then the change in parentheses, for example "1 (+1)":
        - bold "new" if item was not in prior top 25
        - bold "-" if no movement
        - "+N" in red if position improved (moved up)
        - "-N" in green if position decreased (moved down)
    - On Stats - Top IPs the Total QID Count also shows its change from the prior month, for example "17 (+3)": "+N" red, "-N" green, a bold "-" when unchanged,
      and a bold "new" when the IP has no Vuln or Practice rows in the prior month.
    - On Stats - Top QIDs the Total Hosts also shows its change from the prior month in the same way, for example "12 (+3)": the number of distinct hosts with that
      QID, compared with the prior month. "new" means no host had that QID (as a Vuln or Practice) in the prior month.
    - Stats tables are split into separate Stats - Top IPs and Stats - Top QIDs worksheets.
    - Stats table detail rows are grouped, compact, and explicitly collapsed by default for expandable drill-down.
    - Detail column-header rows shown after expanding a stats group are bolded.
    - Creates a Type Severity worksheet showing current counts and prior-month changes by Type and Severity.
    - Stats charts are vertical stacked columns.
    - Chart helper data is placed starting in column BA.
    - Chart values are centered above each vertical column, rotated 90 degrees with V at the bottom and T at the top.
    - Chart labels use wider spacing between V, P, and T values.
    - Chart columns use GapWidth 100 for thinner bars without oversized chart dimensions.
    - Chart value labels use 10pt font.
    - Chart labels use forced Inside Base label positioning with a 0.2 inch data-label left margin.
    - Top 25 QIDs chart uses approximately half the previous label spacing.
    - Two more charts follow the two Top 25 charts: Vuln and Practice findings by severity (prior month next to current month), and the number of Vuln and Practice
      findings that are new (red), unchanged (gray), and resolved (green).
    - Top 25 QIDs detail header uses "IPs".
    - Top 25 IPs detail QID values are formatted as text and left-aligned.
    - The Top 25 QIDs chart ranks QIDs by distinct total host count.
    - Shows console progress messages with percent complete and elapsed time during major processing stages.
    - After the workbook is created and opened, the script starts again from the beginning with an empty window. The Exit button (or closing the window) quits.
      If a data warning is answered No, or an error stops the workbook, the window returns with the earlier selections filled in.
    - Runtime guards: a OneDrive file that is only in the cloud is not read for the status line (reading it would download it and freeze the window);
      paths that are too long for Windows (260 characters) or for saving in Excel (218) are reported before the work starts; Windows reserved file names
      (CON, NUL, ...) are refused; the output folder is test-written before any work starts; a CSV over Excel's 1,048,576-row limit, or running out of memory
      (including 32-bit PowerShell), gives a clear message. An error inside the window is caught and shown instead of closing the script.
    - Large files: comparison keys and the Vuln/Practice rows are worked out once and reused, each stats detail table reads only its own rows, and the raw CSV text is not copied.
      Cells longer than Excel's 32,767-character limit are shortened, and text that starts with = + - or @ (in the columns that can carry text from the scanned network,
      and in the stats tables) is stored as text so Excel does not read it as a formula.
    - Confirms the output workbook exists and is not empty before reporting success. If Excel cannot open it automatically, the workbook is still reported as created.
    - Makes Changes the left-most and active worksheet when opened (Unchanged is second).
.NOTES
    Requires Microsoft Excel to be installed because this script uses Excel COM automation.
    The Qualys download needs a Qualys account with API access. HTML, XML, and PDF downloads also need Report Share enabled and a scan report template.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$InitialDirectory = (Get-Location).Path

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

# Script-level state (initialized here because strict mode rejects undefined variables).
$Script:CompareQualysCsvsStartTime = $null
$Script:QualysScanCache = $null
$Script:QualysTemplateCache = $null
$Script:QualysCancelMessage = "The Qualys download was canceled."
$Script:QualysQuickInfoCache = @{}
$Script:UseUtcDates = $false
$Script:QualysApprovedHosts = @{}
$Script:LastUiErrorAt = [datetime]::MinValue

# Names of the two comparison worksheets. Change them here if you prefer other names.
$Script:ChangesSheetName = "Changes"
$Script:UnchangedSheetName = "Unchanged"

# Safety net for the windows: an error inside an event handler is shown in a message box and in the console,
# and the program keeps running, instead of the default "unhandled exception" dialog that can end the script.
try {
    [System.Windows.Forms.Application]::SetUnhandledExceptionMode([System.Windows.Forms.UnhandledExceptionMode]::CatchException)
}
catch {
    # Not possible when a window already exists (for example in some editors); the handlers still have their own error handling.
}

[System.Windows.Forms.Application]::add_ThreadException({
    param($sender, $e)

    try {
        $message = [string]$e.Exception.Message
        Write-Host ("WINDOW ERROR: {0}" -f ($message -replace "(\r?\n)+", " ")) -ForegroundColor Red

        # At most one message box every two seconds, so a repeating error cannot bury the user in dialogs.
        if (((Get-Date) - $Script:LastUiErrorAt).TotalSeconds -gt 2) {
            $Script:LastUiErrorAt = Get-Date

            [void][System.Windows.Forms.MessageBox]::Show(
                ("Something went wrong in this window, but the program is still running.`r`n`r`n{0}" -f $message),
                "Compare Qualys CSVs",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Warning
            )
        }
    }
    catch {
        # Nothing more can be done here.
    }
})

function Test-BlankText {
    param(
        [AllowNull()]
        [string]$Text
    )

    if ($null -eq $Text) {
        return $true
    }

    if ($Text.Trim().Length -eq 0) {
        return $true
    }

    return $false
}

function Release-ComObject {
    param(
        [Parameter(ValueFromPipeline)]
        [object]$ComObject
    )

    process {
        if ($null -ne $ComObject) {
            try {
                [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($ComObject)
            }
            catch {
                # Ignore COM cleanup errors.
            }
        }
    }
}

function Write-ConsoleProgress {
    param(
        [Parameter(Mandatory)]
        [int]$PercentComplete,

        [Parameter(Mandatory)]
        [string]$Activity,

        [AllowNull()]
        [string]$Status = ""
    )

    if ($PercentComplete -lt 0) {
        $PercentComplete = 0
    }

    if ($PercentComplete -gt 100) {
        $PercentComplete = 100
    }

    if (Test-BlankText -Text $Status) {
        $Status = $Activity
    }

    if ($null -eq $Script:CompareQualysCsvsStartTime) {
        $Script:CompareQualysCsvsStartTime = Get-Date
    }

    $elapsed = (Get-Date) - $Script:CompareQualysCsvsStartTime
    $elapsedText = "{0:00}:{1:00}:{2:00}" -f [int][Math]::Floor($elapsed.TotalHours), $elapsed.Minutes, $elapsed.Seconds

    # Console message only. No progress bar.
    Write-Host ("[{0,3}%] [Elapsed {1}] {2}" -f $PercentComplete, $elapsedText, $Status) -ForegroundColor Cyan
}

function Get-NewestCsvFile {
    param(
        [Parameter(Mandatory)]
        [string]$DirectoryPath
    )

    if (-not (Test-Path -LiteralPath $DirectoryPath)) {
        return $null
    }

    $csvFiles = @(
        Get-ChildItem -LiteralPath $DirectoryPath -Filter "*.csv" -File |
            Sort-Object LastWriteTime -Descending
    )

    if ($csvFiles.Count -eq 0) {
        return $null
    }

    return $csvFiles[0]
}

function Get-NextOldestCsvFile {
    param(
        [Parameter(Mandatory)]
        [string]$DirectoryPath,

        [Parameter(Mandatory)]
        [System.IO.FileInfo]$CurrentCsvFile
    )

    if (-not (Test-Path -LiteralPath $DirectoryPath)) {
        return $null
    }

    $csvFiles = @(
        Get-ChildItem -LiteralPath $DirectoryPath -Filter "*.csv" -File |
            Sort-Object LastWriteTime -Descending
    )

    if ($csvFiles.Count -lt 2) {
        return $null
    }

    $olderCandidates = @(
        $csvFiles |
            Where-Object {
                $_.FullName -ne $CurrentCsvFile.FullName -and
                $_.LastWriteTime -lt $CurrentCsvFile.LastWriteTime
            } |
            Sort-Object LastWriteTime -Descending
    )

    if ($olderCandidates.Count -gt 0) {
        return $olderCandidates[0]
    }

    $differentCandidates = @(
        $csvFiles |
            Where-Object {
                $_.FullName -ne $CurrentCsvFile.FullName
            } |
            Sort-Object LastWriteTime -Descending
    )

    if ($differentCandidates.Count -gt 0) {
        return $differentCandidates[0]
    }

    return $null
}

# ------------------------------------------------------------
# Expected CSV layout and selection checks
# ------------------------------------------------------------

# Header line that marks the start of the data in a Qualys/Internal CSV (quotes optional, case-insensitive).
$Script:QualysHeaderLinePattern = '^"?IP"?[ \t]*,[ \t]*"?DNS"?[ \t]*(?:,|\r?$)'

# Column positions the script reads by index. If a header differs, the user is warned before continuing.
$Script:RequiredQualysColumns = @(
    [pscustomobject]@{ Index = 0;  Name = "IP" },
    [pscustomobject]@{ Index = 1;  Name = "DNS" },
    [pscustomobject]@{ Index = 5;  Name = "QID" },
    [pscustomobject]@{ Index = 6;  Name = "Title" },
    [pscustomobject]@{ Index = 7;  Name = "Type" },
    [pscustomobject]@{ Index = 8;  Name = "Severity" },
    [pscustomobject]@{ Index = 9;  Name = "Port" },
    [pscustomobject]@{ Index = 16; Name = "Threat" },
    [pscustomobject]@{ Index = 24; Name = "Category" }
)

function Get-CleanPathText {
    param(
        [AllowNull()]
        [string]$Text
    )

    if (Test-BlankText -Text $Text) {
        return ""
    }

    return $Text.Trim().Trim('"').Trim()
}

function Get-ExistingFolderFromPathText {
    param(
        [AllowNull()]
        [string]$Text,

        [Parameter(Mandatory)]
        [string]$Fallback
    )

    $cleanText = Get-CleanPathText -Text $Text

    if (-not (Test-BlankText -Text $cleanText)) {
        try {
            if (Test-Path -LiteralPath $cleanText -PathType Container) {
                return $cleanText
            }

            $parentFolder = [System.IO.Path]::GetDirectoryName($cleanText)

            if (-not (Test-BlankText -Text $parentFolder) -and (Test-Path -LiteralPath $parentFolder -PathType Container)) {
                return $parentFolder
            }
        }
        catch {
            # Fall through to the fallback folder.
        }
    }

    return $Fallback
}

function Get-HeaderFieldsFromLine {
    param(
        [Parameter(Mandatory)]
        [string]$HeaderLine
    )

    $stringReader = $null
    $parser = $null
    $fields = $null

    try {
        $stringReader = New-Object System.IO.StringReader($HeaderLine)
        $parser = New-Object Microsoft.VisualBasic.FileIO.TextFieldParser($stringReader)
        $parser.TextFieldType = [Microsoft.VisualBasic.FileIO.FieldType]::Delimited
        $parser.SetDelimiters(",")
        $parser.HasFieldsEnclosedInQuotes = $true
        $parser.TrimWhiteSpace = $false

        if (-not $parser.EndOfData) {
            $fields = $parser.ReadFields()
        }
    }
    catch {
        $fields = @($HeaderLine -split ",")
    }
    finally {
        if ($null -ne $parser) { $parser.Close(); $parser.Dispose() }
        if ($null -ne $stringReader) { $stringReader.Close(); $stringReader.Dispose() }
    }

    if ($null -eq $fields) {
        return @()
    }

    return @($fields)
}

function Test-QualysCsvFormat {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $result = [pscustomobject]@{
        IsValid      = $false
        HeaderLine   = 0
        HeaderFields = @()
        Preview      = (New-Object System.Collections.Generic.List[string])
        Error        = $null
    }

    $stream = $null
    $reader = $null
    $maxLinesToScan = 20000

    try {
        # Shared read access so the file can be checked while it is open in Excel.
        $stream = New-Object System.IO.FileStream(
            $Path,
            [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read,
            [System.IO.FileShare]::ReadWrite
        )
        $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::UTF8, $true)

        $lineNumber = 0

        while ($lineNumber -lt $maxLinesToScan -and $null -ne ($line = $reader.ReadLine())) {
            $lineNumber++
            $text = $line.TrimStart([char]0xFEFF)

            if ($text -match $Script:QualysHeaderLinePattern) {
                $result.IsValid = $true
                $result.HeaderLine = $lineNumber
                $result.HeaderFields = @(Get-HeaderFieldsFromLine -HeaderLine $text)
                break
            }

            if ($result.Preview.Count -lt 3 -and -not (Test-BlankText -Text $text)) {
                if ($text.Length -gt 110) {
                    $text = $text.Substring(0, 110) + "..."
                }
                [void]$result.Preview.Add($text)
            }
        }
    }
    catch {
        $result.Error = $_.Exception.Message
    }
    finally {
        if ($null -ne $reader) { $reader.Dispose() }
        if ($null -ne $stream) { $stream.Dispose() }
    }

    return $result
}

function Get-QualysHeaderColumnProblems {
    param(
        [AllowNull()]
        [object]$HeaderFields,

        [Parameter(Mandatory)]
        [string]$Label
    )

    $problems = New-Object System.Collections.Generic.List[string]
    $fields = @()

    if ($null -ne $HeaderFields) {
        $fields = @($HeaderFields)
    }

    foreach ($column in $Script:RequiredQualysColumns) {
        $actual = ""

        if ($column.Index -lt $fields.Count -and $null -ne $fields[$column.Index]) {
            $actual = ([string]$fields[$column.Index]).Trim()
        }

        if (-not $actual.Equals($column.Name, [System.StringComparison]::OrdinalIgnoreCase)) {
            if ($actual.Length -eq 0) {
                $actual = "(missing)"
            }

            [void]$problems.Add(("{0}: column {1} should be '{2}' but is '{3}'." -f $Label, ($column.Index + 1), $column.Name, $actual))
        }
    }

    return ,$problems
}

function Get-CsvFileFromText {
    param(
        [AllowNull()]
        [string]$PathText,

        [Parameter(Mandatory)]
        [string]$Label
    )

    $cleanText = Get-CleanPathText -Text $PathText

    if (Test-BlankText -Text $cleanText) {
        return [pscustomobject]@{
            File         = $null
            HeaderFields = @()
            Error        = "Select the $Label."
        }
    }

    if (-not (Test-Path -LiteralPath $cleanText -PathType Leaf)) {
        return [pscustomobject]@{
            File         = $null
            HeaderFields = @()
            Error        = "The $Label could not be found:`r`n`r`n$cleanText`r`n`r`nThe file may have been moved, renamed, deleted, or may no longer be available through OneDrive."
        }
    }

    try {
        $file = Get-Item -LiteralPath $cleanText -ErrorAction Stop
    }
    catch {
        return [pscustomobject]@{
            File         = $null
            HeaderFields = @()
            Error        = "The $Label could not be opened:`r`n`r`n$cleanText`r`n`r`n$($_.Exception.Message)"
        }
    }

    if ($file.Extension.ToLowerInvariant() -ne ".csv") {
        return [pscustomobject]@{
            File         = $null
            HeaderFields = @()
            Error        = "The $Label is not a .csv file:`r`n`r`n$($file.FullName)"
        }
    }

    $format = Test-QualysCsvFormat -Path $file.FullName

    if (-not [string]::IsNullOrEmpty($format.Error)) {
        return [pscustomobject]@{
            File         = $null
            HeaderFields = @()
            Error        = "The $Label could not be read:`r`n`r`n$($file.FullName)`r`n`r`n$($format.Error)"
        }
    }

    if (-not $format.IsValid) {
        $previewText = "(the file appears to be empty)"

        if ($format.Preview.Count -gt 0) {
            $previewText = ($format.Preview -join "`r`n")
        }

        return [pscustomobject]@{
            File         = $null
            HeaderFields = @()
            Error        = "The $Label does not contain the expected header line beginning with IP,DNS (for example `"IP`",`"DNS`",...), so it cannot be imported:`r`n`r`n$($file.FullName)`r`n`r`nFirst lines of the file:`r`n$previewText"
        }
    }

    return [pscustomobject]@{
        File         = $file
        HeaderFields = @($format.HeaderFields)
        Error        = $null
    }
}

function Test-FolderIsWritable {
    # Creates a tiny file that deletes itself when closed. Returns $null when the folder can be written to, otherwise the reason.
    param(
        [Parameter(Mandatory)]
        [string]$FolderPath
    )

    $stream = $null

    try {
        $probePath = Join-Path -Path $FolderPath -ChildPath (".compare-write-test-{0}.tmp" -f [guid]::NewGuid().ToString("N"))
        $stream = New-Object System.IO.FileStream($probePath, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None, 1, [System.IO.FileOptions]::DeleteOnClose)
        $stream.WriteByte(0)

        return $null
    }
    catch {
        return $_.Exception.Message
    }
    finally {
        if ($null -ne $stream) { $stream.Dispose() }
    }
}

function Test-CompareQualysSelections {
    param(
        [AllowNull()]
        [string]$CurrentPath,

        [AllowNull()]
        [string]$PreviousPath,

        [AllowNull()]
        [string]$OutputPath
    )

    $result = [pscustomobject]@{
        IsValid             = $false
        Message             = ""
        FocusField          = ""
        Warnings            = (New-Object System.Collections.Generic.List[string])
        CurrentCsv          = $null
        PreviousCsv         = $null
        CurrentInfo         = $null
        PreviousInfo        = $null
        OutputPath          = $null
        OutputFolder        = $null
        OutputFolderMissing = $false
        OutputExists        = $false
        OutputAuto          = $false
        PathWarning         = ""
    }

    $currentCheck = Get-CsvFileFromText -PathText $CurrentPath -Label "current month CSV file"
    if ($null -ne $currentCheck.Error) {
        $result.Message = $currentCheck.Error
        $result.FocusField = "Current"
        return $result
    }

    $previousCheck = Get-CsvFileFromText -PathText $PreviousPath -Label "prior month CSV file"
    if ($null -ne $previousCheck.Error) {
        $result.Message = $previousCheck.Error
        $result.FocusField = "Previous"
        return $result
    }

    if ($currentCheck.File.FullName -ieq $previousCheck.File.FullName) {
        $result.Message = "The current month CSV and the prior month CSV cannot be the same file."
        $result.FocusField = "Previous"
        return $result
    }

    $outputText = Get-CleanPathText -Text $OutputPath

    if (Test-BlankText -Text $outputText) {
        $result.Message = "Enter or browse to the output XLSX file name and path."
        $result.FocusField = "Output"
        return $result
    }

    if (-not [System.IO.Path]::IsPathRooted($outputText)) {
        $outputText = Join-Path -Path (Get-Location).Path -ChildPath $outputText
    }

    try {
        $outputFullPath = [System.IO.Path]::GetFullPath($outputText)
    }
    catch {
        $result.Message = "The output path is not valid, or it is too long:`r`n`r`n$outputText"
        $result.FocusField = "Output"
        return $result
    }

    if ($outputFullPath.Length -ge 260) {
        $result.Message = "The output path is {0} characters long. Windows programs, including Excel, cannot use paths of 260 characters or more. Choose a shorter folder or file name:`r`n`r`n{1}" -f $outputFullPath.Length, $outputFullPath
        $result.FocusField = "Output"
        return $result
    }

    if ([System.IO.Path]::GetExtension($outputFullPath).ToLowerInvariant() -ne ".xlsx") {
        $result.Message = "The output file name must end with .xlsx:`r`n`r`n$outputFullPath"
        $result.FocusField = "Output"
        return $result
    }

    if (Test-QualysReservedFileName -Name ([System.IO.Path]::GetFileNameWithoutExtension($outputFullPath))) {
        $result.Message = "Windows does not allow that output file name (CON, PRN, AUX, NUL, COM1-9 and LPT1-9 are reserved):`r`n`r`n$outputFullPath"
        $result.FocusField = "Output"
        return $result
    }

    if (Test-Path -LiteralPath $outputFullPath -PathType Container) {
        $result.Message = "The output path is a folder. Enter a file name ending with .xlsx:`r`n`r`n$outputFullPath"
        $result.FocusField = "Output"
        return $result
    }

    if ($outputFullPath -ieq $currentCheck.File.FullName -or $outputFullPath -ieq $previousCheck.File.FullName) {
        $result.Message = "The output file cannot be the same as one of the input CSV files."
        $result.FocusField = "Output"
        return $result
    }

    $outputFolder = [System.IO.Path]::GetDirectoryName($outputFullPath)

    if (Test-BlankText -Text $outputFolder) {
        $result.Message = "The output path does not contain a folder:`r`n`r`n$outputFullPath"
        $result.FocusField = "Output"
        return $result
    }

    # Fail now, not after the workbook has been built, if the folder cannot be written to.
    if (Test-Path -LiteralPath $outputFolder -PathType Container) {
        $writeProblem = Test-FolderIsWritable -FolderPath $outputFolder

        if ($null -ne $writeProblem) {
            $result.Message = "The output folder cannot be written to:`r`n`r`n$outputFolder`r`n`r`n$writeProblem"
            $result.FocusField = "Output"
            return $result
        }
    }

    $outputExists = Test-Path -LiteralPath $outputFullPath -PathType Leaf

    if ($outputExists) {
        # Fail now, rather than after the workbook has been built, if the existing file is open in Excel.
        $lockStream = $null

        try {
            $lockStream = [System.IO.File]::Open(
                $outputFullPath,
                [System.IO.FileMode]::Open,
                [System.IO.FileAccess]::ReadWrite,
                [System.IO.FileShare]::None
            )
        }
        catch {
            $result.Message = "The output file exists but cannot be overwritten. It may be open in Excel or read-only:`r`n`r`n$outputFullPath"
            $result.FocusField = "Output"
            return $result
        }
        finally {
            if ($null -ne $lockStream) {
                $lockStream.Close()
                $lockStream.Dispose()
            }
        }
    }

    # Excel cannot save a workbook when the full path is longer than 218 characters (the exact limit depends on the Excel version).
    if ($outputFullPath.Length -gt 218) {
        $result.PathWarning = "The output path is {0} characters long. Excel often cannot save a workbook when the full path is longer than 218 characters, so saving may fail at the end:`r`n`r`n{1}`r`n`r`nContinue anyway? (Choose No to pick a shorter path.)" -f $outputFullPath.Length, $outputFullPath
    }

    # Soft checks: the selections are usable, but the user must confirm before continuing.
    foreach ($problem in (Get-QualysHeaderColumnProblems -HeaderFields $currentCheck.HeaderFields -Label "Current month CSV")) {
        [void]$result.Warnings.Add($problem)
    }

    foreach ($problem in (Get-QualysHeaderColumnProblems -HeaderFields $previousCheck.HeaderFields -Label "Prior month CSV")) {
        [void]$result.Warnings.Add($problem)
    }

    if (@($currentCheck.HeaderFields).Count -ne @($previousCheck.HeaderFields).Count) {
        [void]$result.Warnings.Add(("The two CSV files have a different number of columns (current: {0}, prior: {1}), so they may be different export types." -f @($currentCheck.HeaderFields).Count, @($previousCheck.HeaderFields).Count))
    }

    # Scan launch date/time and network type of each file (used for the order check and the worksheet names).
    # A failure here is not fatal; the file is then treated as having no launch date.
    try {
        $result.CurrentInfo = Get-QualysCsvQuickInfo -Path $currentCheck.File.FullName
    }
    catch {
        $result.CurrentInfo = $null
    }

    try {
        $result.PreviousInfo = Get-QualysCsvQuickInfo -Path $previousCheck.File.FullName
    }
    catch {
        $result.PreviousInfo = $null
    }

    $result.IsValid = $true
    $result.CurrentCsv = $currentCheck.File
    $result.PreviousCsv = $previousCheck.File
    $result.OutputPath = $outputFullPath
    $result.OutputFolder = $outputFolder
    $result.OutputFolderMissing = -not (Test-Path -LiteralPath $outputFolder -PathType Container)
    $result.OutputExists = $outputExists

    return $result
}

# ------------------------------------------------------------
# Scan launch date/time and network type (internal / external) detection
# ------------------------------------------------------------

# The quick check reads only the start of a CSV. This is how many characters it reads (4 million, about 8 MB in memory).
# It is used for the status line in the window. The full check of every row happens later, when the workbook is built.
$Script:QualysQuickInfoMaxChars = 4194304

# In-memory copy of the remembered launch times, refreshed when the file on disk changes.
$Script:QualysLaunchRegistryCache = $null
$Script:QualysLaunchRegistryStamp = $null

# ------------------------------------------------------------
# Time zones: every launch time is kept as UTC
# ------------------------------------------------------------
# Qualys reports times in UTC (the scan list and the Host Scan Time lines). A launch time is therefore stored and compared as a
# UTC instant, which is exact and does not depend on the computer's time zone or on daylight saving time.
# Only the DATE used in names depends on a choice: the local date or the UTC date. They differ for scans launched near midnight
# (for example 9:30 PM in New York is already the next day in UTC). The choice is the "UTC dates" box in the window and is remembered.

function ConvertTo-QualysUtc {
    # Returns the instant as a UTC DateTime. A time without a time zone (Unspecified) is read as local time.
    param(
        [Parameter(Mandatory)]
        [datetime]$Time
    )

    if ($Time.Kind -eq [System.DateTimeKind]::Utc) {
        return $Time
    }

    if ($Time.Kind -eq [System.DateTimeKind]::Local) {
        return $Time.ToUniversalTime()
    }

    try {
        return [System.TimeZoneInfo]::ConvertTimeToUtc($Time, [System.TimeZoneInfo]::Local)
    }
    catch {
        # A local time that does not exist (the hour skipped when the clocks go forward).
        return [System.DateTime]::SpecifyKind($Time, [System.DateTimeKind]::Local).ToUniversalTime()
    }
}

function Get-QualysDateText {
    <#
        A date or time of an instant as text, as a local or a UTC date.
        The default follows the "UTC dates" choice; -ForceLocal and -ForceUtc override it.
    #>
    param(
        [Parameter(Mandatory)]
        [object]$Time,

        [Parameter(Mandatory)]
        [string]$Format,

        [switch]$ForceLocal,

        [switch]$ForceUtc
    )

    $utc = ConvertTo-QualysUtc -Time ([datetime]$Time)
    $useUtc = [bool]$Script:UseUtcDates

    if ($ForceLocal) {
        $useUtc = $false
    }

    if ($ForceUtc) {
        $useUtc = $true
    }

    if ($useUtc) {
        return $utc.ToString($Format, [System.Globalization.CultureInfo]::InvariantCulture)
    }

    return $utc.ToLocalTime().ToString($Format, [System.Globalization.CultureInfo]::InvariantCulture)
}

function Test-QualysDateTextHasZone {
    # Does the date text say which time zone it is in (Z, GMT, UTC, or an offset such as -0400 or +02:00)?
    param(
        [AllowNull()]
        [string]$Text
    )

    if (Test-BlankText -Text $Text) {
        return $false
    }

    return [bool]([regex]::IsMatch($Text.Trim().Trim('"'), '(?i)(\bGMT\b|\bUTC\b|\d\s*Z\s*$|[+-]\d{2}:?\d{2}\s*\)?\s*$)'))
}

function ConvertFrom-QualysDateText {
    <#
        Reads the date/time formats found in Qualys CSV files and returns the instant as a UTC DateTime, or $null when
        the text is not a date/time that is recognized. Formats:
          1. ISO 8601                      2026-10-02T21:07:44Z
          2. US style, with an optional    10/02/2026 at 5:07:44 PM (GMT-0400)
             "at", AM/PM, and GMT offset
             If the first number is above 12 it is read as the day (31/12/2026), because a month cannot be above 12.
             A date such as 03/04/2026 is read as March 4 (US order) because it cannot be told apart from April 3.
          3. Host Scan Time style          Fri, Oct 02 2026, 21:07:44 GMT
        A date and time with no time zone is read as UTC when -AssumeUtc is given (Qualys API output is UTC), and as
        local time otherwise.
    #>
    param(
        [AllowNull()]
        [string]$Text,

        [switch]$AssumeUtc
    )

    if (Test-BlankText -Text $Text) {
        return $null
    }

    $t = $Text.Trim().Trim('"').Trim()
    $invariant = [System.Globalization.CultureInfo]::InvariantCulture

    # 1. ISO 8601
    $match = [regex]::Match($t, '^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?')

    if ($match.Success) {
        try {
            $parsed = [datetime]::Parse($match.Value, $invariant, [System.Globalization.DateTimeStyles]::RoundtripKind)

            if ($parsed.Kind -eq [System.DateTimeKind]::Unspecified -and $AssumeUtc) {
                return [System.DateTime]::SpecifyKind($parsed, [System.DateTimeKind]::Utc)
            }

            return (ConvertTo-QualysUtc -Time $parsed)
        }
        catch {
            # Not an ISO date/time; try the next format.
        }
    }

    # 2. US style
    $match = [regex]::Match($t, '(?i)^(\d{1,2})/(\d{1,2})/(\d{4})\s+(?:at\s+)?(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(AM|PM)?\s*(?:\(?\s*GMT\s*([+-])(\d{2}):?(\d{2})\s*\)?)?')

    if ($match.Success) {
        try {
            $month = [int]$match.Groups[1].Value
            $day = [int]$match.Groups[2].Value

            # A first number above 12 can only be a day (day/month/year order).
            if ($month -gt 12 -and $day -le 12) {
                $swap = $month
                $month = $day
                $day = $swap
            }

            $year = [int]$match.Groups[3].Value
            $hour = [int]$match.Groups[4].Value
            $minute = [int]$match.Groups[5].Value
            $second = 0

            if ($match.Groups[6].Success) {
                $second = [int]$match.Groups[6].Value
            }

            $meridiem = $match.Groups[7].Value.ToUpperInvariant()

            if ($meridiem -eq "PM" -and $hour -lt 12) {
                $hour = $hour + 12
            }

            if ($meridiem -eq "AM" -and $hour -eq 12) {
                $hour = 0
            }

            $stamp = New-Object System.DateTime($year, $month, $day, $hour, $minute, $second)

            if ($match.Groups[8].Success) {
                $sign = 1

                if ($match.Groups[8].Value -eq "-") {
                    $sign = -1
                }

                $offset = New-Object System.TimeSpan(($sign * [int]$match.Groups[9].Value), ($sign * [int]$match.Groups[10].Value), 0)
                $withOffset = New-Object System.DateTimeOffset($stamp, $offset)

                return $withOffset.UtcDateTime
            }

            if ($AssumeUtc) {
                return [System.DateTime]::SpecifyKind($stamp, [System.DateTimeKind]::Utc)
            }

            return (ConvertTo-QualysUtc -Time $stamp)
        }
        catch {
            # Not a valid date/time; try the next format.
        }
    }

    # 3. Host Scan Time style (always GMT)
    $match = [regex]::Match($t, '(?i)^(?:[A-Za-z]{3},?\s+)?([A-Za-z]{3})\s+(\d{1,2})\s+(\d{4}),?\s+(\d{1,2}):(\d{2}):(\d{2})\s*GMT')

    if ($match.Success) {
        try {
            $monthNames = @("jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec")
            $monthIndex = [array]::IndexOf($monthNames, $match.Groups[1].Value.ToLowerInvariant())

            if ($monthIndex -ge 0) {
                $utc = New-Object System.DateTime([int]$match.Groups[3].Value, ($monthIndex + 1), [int]$match.Groups[2].Value, [int]$match.Groups[4].Value, [int]$match.Groups[5].Value, [int]$match.Groups[6].Value, [System.DateTimeKind]::Utc)

                return $utc
            }
        }
        catch {
            # Not a valid date/time.
        }
    }

    return $null
}

function Test-QualysLaunchPlausible {
    # A scan launch time must be after the year 2000 and not more than two days in the future.
    # Anything else is a parsing mistake (for example a day and a month read the wrong way round) or a wrong clock.
    param(
        [AllowNull()]
        [object]$Time
    )

    if ($null -eq $Time) {
        return $false
    }

    $utc = ConvertTo-QualysUtc -Time ([datetime]$Time)
    $earliest = New-Object System.DateTime(2000, 1, 1, 0, 0, 0, [System.DateTimeKind]::Utc)

    return (($utc -ge $earliest) -and ($utc -le [System.DateTime]::UtcNow.AddDays(2)))
}

function Format-QualysTimeText {
    <#
        A launch time as text. By default it follows the "UTC dates" choice. When the local date and the UTC date are
        different (a scan near midnight) the other date is added, so the difference is never hidden.
        -AlwaysLocal is for times that are local by nature, such as a file creation date.
    #>
    param(
        [AllowNull()]
        [object]$Time,

        [switch]$AlwaysLocal
    )

    if ($null -eq $Time) {
        return "not found"
    }

    $invariant = [System.Globalization.CultureInfo]::InvariantCulture
    $utc = ConvertTo-QualysUtc -Time ([datetime]$Time)
    $local = $utc.ToLocalTime()

    if ($AlwaysLocal) {
        return $local.ToString("yyyy-MM-dd HH:mm", $invariant)
    }

    $datesDiffer = ($utc.ToString("yyyyMMdd", $invariant) -ne $local.ToString("yyyyMMdd", $invariant))

    if ($Script:UseUtcDates) {
        $text = $utc.ToString("yyyy-MM-dd HH:mm", $invariant) + " UTC"

        if ($datesDiffer) {
            $text += " (local date " + $local.ToString("yyyy-MM-dd", $invariant) + ")"
        }

        return $text
    }

    $text = $local.ToString("yyyy-MM-dd HH:mm", $invariant)

    if ($datesDiffer) {
        $text += " (UTC date " + $utc.ToString("yyyy-MM-dd", $invariant) + ")"
    }

    return $text
}

function Get-QualysApproximateDateNote {
    <#
        A launch time taken from the first host start is a little later than the real launch. If it falls in the first hour
        after midnight (in the date basis in use), the real launch may have been on the previous day. Returns a note or $null.
    #>
    param(
        [AllowNull()]
        [object]$Info,

        [string]$Label = "The file"
    )

    if ($null -eq $Info -or $null -eq $Info.Launch -or -not $Info.Approximate) {
        return $null
    }

    $utc = ConvertTo-QualysUtc -Time ([datetime]$Info.Launch)
    $basis = "local"
    $stamp = $utc.ToLocalTime()

    if ($Script:UseUtcDates) {
        $basis = "UTC"
        $stamp = $utc
    }

    $minutes = [int][Math]::Floor($stamp.TimeOfDay.TotalMinutes)

    if ($minutes -ge 60) {
        return $null
    }

    return ("{0}: the launch time is approximate (the first host start) and is only {1} minute(s) after midnight ({2} time), so the scan may really have been launched on the previous day. The worksheet name uses {3}." -f $Label, $minutes, $basis, (Get-QualysDateText -Time $utc -Format "yyyyMMdd"))
}

# ------------------------------------------------------------
# Remembered launch times of CSV files downloaded by this script
# ------------------------------------------------------------

function Get-QualysLaunchRegistryPath {
    return (Join-Path -Path $env:APPDATA -ChildPath "CompareQualysCSVs\launch-times.json")
}

function Read-QualysLaunchRegistry {
    # The list is kept in memory and only read again when the file on disk has changed.
    $entries = New-Object System.Collections.Generic.List[object]

    try {
        $path = Get-QualysLaunchRegistryPath

        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            $Script:QualysLaunchRegistryCache = $entries
            $Script:QualysLaunchRegistryStamp = $null
            return ,$entries
        }

        $stamp = (Get-Item -LiteralPath $path).LastWriteTimeUtc.Ticks

        if ($null -ne $Script:QualysLaunchRegistryCache -and $null -ne $Script:QualysLaunchRegistryStamp -and $Script:QualysLaunchRegistryStamp -eq $stamp) {
            return ,$Script:QualysLaunchRegistryCache
        }

        $saved = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json

        foreach ($entry in @($saved)) {
            if ($null -ne $entry -and
                $null -ne $entry.PSObject.Properties["Path"] -and
                $null -ne $entry.PSObject.Properties["LaunchUnix"] -and
                $null -ne $entry.PSObject.Properties["Length"]) {
                [void]$entries.Add($entry)
            }
        }

        $Script:QualysLaunchRegistryCache = $entries
        $Script:QualysLaunchRegistryStamp = $stamp
    }
    catch {
        # The registry is a convenience only; a damaged file is ignored.
        $Script:QualysLaunchRegistryCache = $null
        $Script:QualysLaunchRegistryStamp = $null
    }

    return ,$entries
}

function Save-QualysLaunchRecord {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][datetime]$Launch,
        [AllowNull()][string]$Ref,
        [AllowNull()][string]$Title,
        [Parameter(Mandatory)][long]$Length
    )

    $tempPath = $null

    try {
        $epoch = New-Object System.DateTime(1970, 1, 1, 0, 0, 0, [System.DateTimeKind]::Utc)
        $unix = [long][Math]::Floor(((ConvertTo-QualysUtc -Time $Launch) - $epoch).TotalSeconds)
        $fullPath = [System.IO.Path]::GetFullPath($Path)
        $kept = New-Object System.Collections.Generic.List[object]

        foreach ($entry in (Read-QualysLaunchRegistry)) {
            if (-not ([string]$entry.Path).Equals($fullPath, [System.StringComparison]::OrdinalIgnoreCase)) {
                [void]$kept.Add($entry)
            }
        }

        [void]$kept.Add([pscustomobject]@{
            Path       = $fullPath
            LaunchUnix = $unix
            Ref        = [string]$Ref
            Title      = [string]$Title
            Length     = $Length
            Saved      = (Get-Date).ToString("s")
        })

        # Keep the file small: only the most recent downloads are remembered.
        while ($kept.Count -gt 300) {
            $kept.RemoveAt(0)
        }

        $registryPath = Get-QualysLaunchRegistryPath
        $folder = [System.IO.Path]::GetDirectoryName($registryPath)

        if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
            [void](New-Item -ItemType Directory -Path $folder -Force -ErrorAction Stop)
        }

        # Write to a temporary file with a name of its own first and then replace the real one, so a crash cannot leave a
        # half-written file and two copies of the script cannot write the same temporary file.
        $tempPath = $registryPath + "." + [guid]::NewGuid().ToString("N") + ".tmp"
        ConvertTo-Json -InputObject @($kept.ToArray()) -Depth 3 | Set-Content -LiteralPath $tempPath -Encoding UTF8 -ErrorAction Stop
        Move-Item -LiteralPath $tempPath -Destination $registryPath -Force -ErrorAction Stop
        $tempPath = $null

        $Script:QualysLaunchRegistryCache = $null
        $Script:QualysLaunchRegistryStamp = $null
    }
    catch {
        # The registry is a convenience only.
        if ($null -ne $tempPath) {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Find-QualysLaunchRecord {
    <#
        Returns the remembered scan for a file (Launch as a UTC DateTime, Ref, Title, Moved), or $null.
        The file size must match, so a file that was replaced or edited after the download is not matched.
        If the file was moved or its folder renamed, a record with the same file name and size is used, but only
        when every such record has the same launch time.
    #>
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][long]$Length
    )

    $fullPath = [System.IO.Path]::GetFullPath($Path)
    $fileName = [System.IO.Path]::GetFileName($fullPath)
    $exact = $null
    $sameName = New-Object System.Collections.Generic.List[object]

    foreach ($entry in (Read-QualysLaunchRegistry)) {
        try {
            if ([long]$entry.Length -ne $Length) {
                continue
            }

            $entryPath = [string]$entry.Path

            if ($entryPath.Equals($fullPath, [System.StringComparison]::OrdinalIgnoreCase)) {
                $exact = $entry
            }
            elseif ([System.IO.Path]::GetFileName($entryPath).Equals($fileName, [System.StringComparison]::OrdinalIgnoreCase)) {
                [void]$sameName.Add($entry)
            }
        }
        catch {
            # Ignore a damaged entry.
        }
    }

    $found = $exact
    $moved = $false

    if ($null -eq $found -and $sameName.Count -gt 0) {
        $agree = $true

        foreach ($candidate in $sameName) {
            if ([long]$candidate.LaunchUnix -ne [long]$sameName[0].LaunchUnix) {
                $agree = $false
            }
        }

        if ($agree) {
            $found = $sameName[$sameName.Count - 1]
            $moved = $true
        }
    }

    if ($null -eq $found) {
        return $null
    }

    $epoch = New-Object System.DateTime(1970, 1, 1, 0, 0, 0, [System.DateTimeKind]::Utc)

    return [pscustomobject]@{
        Launch = $epoch.AddSeconds([double]$found.LaunchUnix)
        Ref    = [string]$found.Ref
        Title  = [string]$found.Title
        Moved  = $moved
    }
}

# ------------------------------------------------------------
# Internal / external IP detection
# ------------------------------------------------------------

function Get-IpNetworkKind {
    <#
        Internal: private and non-routable addresses.
          IPv4  10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 127.0.0.0/8 (loopback), 169.254.0.0/16 (link-local),
                100.64.0.0/10 (carrier-grade NAT / shared address space)
          IPv6  ::1, fe80::/10 (link-local), fc00::/7 (unique local)
        External: any other address that can be routed on the internet.
        Unknown: not an IP address, or a special address (0.x.x.x, multicast, reserved).
    #>
    param(
        [AllowNull()]
        [string]$Ip
    )

    if (Test-BlankText -Text $Ip) {
        return "Unknown"
    }

    $text = $Ip.Trim()
    $v4 = [regex]::Match($text, '^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$')

    if ($v4.Success) {
        $a = [int]$v4.Groups[1].Value
        $b = [int]$v4.Groups[2].Value
        $c = [int]$v4.Groups[3].Value
        $d = [int]$v4.Groups[4].Value

        if ($a -gt 255 -or $b -gt 255 -or $c -gt 255 -or $d -gt 255) {
            return "Unknown"
        }

        if ($a -eq 10) { return "Internal" }
        if ($a -eq 172 -and $b -ge 16 -and $b -le 31) { return "Internal" }
        if ($a -eq 192 -and $b -eq 168) { return "Internal" }
        if ($a -eq 127) { return "Internal" }
        if ($a -eq 169 -and $b -eq 254) { return "Internal" }
        if ($a -eq 100 -and $b -ge 64 -and $b -le 127) { return "Internal" }
        if ($a -eq 0 -or $a -ge 224) { return "Unknown" }

        return "External"
    }

    if ($text.Contains(":") -and $text -match '^[0-9A-Fa-f:.]+$') {
        $lower = $text.ToLowerInvariant()

        if ($lower -eq "::1") { return "Internal" }
        if ($lower -eq "::") { return "Unknown" }
        if ($lower -match '^fe[89ab][0-9a-f]:') { return "Internal" }
        if ($lower -match '^f[cd][0-9a-f]{2}:') { return "Internal" }
        if ($lower -match '^ff[0-9a-f]{2}:') { return "Unknown" }

        return "External"
    }

    return "Unknown"
}

function New-QualysNetworkProfile {
    # Internal when at least 90% of the IP addresses are internal, External when at most 10% are, otherwise Mixed.
    param(
        [Parameter(Mandatory)][int]$InternalCount,
        [Parameter(Mandatory)][int]$ExternalCount
    )

    $total = $InternalCount + $ExternalCount
    $kind = "Unknown"

    if ($total -gt 0) {
        $share = [double]$InternalCount / [double]$total

        if ($share -ge 0.9) {
            $kind = "Internal"
        }
        elseif ($share -le 0.1) {
            $kind = "External"
        }
        else {
            $kind = "Mixed"
        }
    }

    $text = "Unknown (no IP addresses found)"

    if ($total -gt 0) {
        if ($kind -eq "Internal" -and $ExternalCount -eq 0) {
            $text = "Internal ({0} IPs)" -f $InternalCount
        }
        elseif ($kind -eq "External" -and $InternalCount -eq 0) {
            $text = "External ({0} IPs)" -f $ExternalCount
        }
        else {
            $text = "{0} ({1} internal, {2} external IPs)" -f $kind, $InternalCount, $ExternalCount
        }
    }

    return [pscustomobject]@{
        Kind          = $kind
        InternalCount = $InternalCount
        ExternalCount = $ExternalCount
        Total         = $total
        Text          = $text
    }
}

function Get-QualysNetworkProfileFromIps {
    param(
        [Parameter(Mandatory)]
        [object]$Ips
    )

    $internalCount = 0
    $externalCount = 0

    foreach ($ip in $Ips) {
        $kind = Get-IpNetworkKind -Ip ([string]$ip)

        if ($kind -eq "Internal") {
            $internalCount++
        }
        elseif ($kind -eq "External") {
            $externalCount++
        }
    }

    return (New-QualysNetworkProfile -InternalCount $internalCount -ExternalCount $externalCount)
}

function Get-QualysNetworkProfileFromRows {
    # Classifies every distinct IP address in column A of the parsed CSV rows (row 0 is the header).
    param(
        [Parameter(Mandatory)]
        [object]$Rows
    )

    $set = New-Object 'System.Collections.Generic.HashSet[string]'

    for ($i = 1; $i -lt $Rows.Count; $i++) {
        $row = $Rows[$i]

        if ($null -ne $row -and $row.Count -gt 0) {
            $ip = [string]$row[0]

            if (-not [string]::IsNullOrWhiteSpace($ip)) {
                [void]$set.Add($ip.Trim())
            }
        }
    }

    return (Get-QualysNetworkProfileFromIps -Ips $set)
}

function Get-NetworkMismatchText {
    # Returns $null when the two files are the same kind of network (or either is unknown); otherwise the warning text.
    param(
        [AllowNull()][object]$CurrentProfile,
        [AllowNull()][object]$PreviousProfile,
        [switch]$Short
    )

    if ($null -eq $CurrentProfile -or $null -eq $PreviousProfile) {
        return $null
    }

    if ($CurrentProfile.Kind -eq "Unknown" -or $PreviousProfile.Kind -eq "Unknown") {
        return $null
    }

    if ($CurrentProfile.Kind -eq $PreviousProfile.Kind) {
        return $null
    }

    if ($Short) {
        return ("Network mismatch: the current month CSV is {0}, but the prior month CSV is {1}. These files may not be comparable." -f $CurrentProfile.Text, $PreviousProfile.Text)
    }

    return ("The two CSV files appear to cover different networks.`r`n`r`n" +
        "Current month CSV: {0}`r`nPrior month CSV: {1}`r`n`r`n" +
        "Private addresses (10.x, 172.16-31.x, 192.168.x and similar) count as internal. An internal scan and an external scan share almost no IP addresses, " +
        "so nearly every row would show as different and the Stats position changes would not be meaningful. One of the files may be the wrong one.") -f $CurrentProfile.Text, $PreviousProfile.Text
}

# ------------------------------------------------------------
# Quick check of a CSV: launch date/time and network type
# ------------------------------------------------------------

function New-QualysInfo {
    # One result object for the quick check and for the full check, so both have the same fields.
    param(
        [Parameter(Mandatory)][System.IO.FileInfo]$Item,
        [AllowNull()][object]$Launch,
        [string]$LaunchSource = "",
        [bool]$Approximate = $false,
        [AllowNull()][string]$Ref = "",
        [AllowNull()][string]$ScanTitle = "",
        [AllowNull()][string]$LaunchNote = "",
        [AllowNull()][object]$Network = $null,
        [bool]$Sampled = $false,
        [AllowNull()][string]$ReadError = $null,
        [bool]$Deferred = $false
    )

    if ($null -eq $Network) {
        $Network = New-QualysNetworkProfile -InternalCount 0 -ExternalCount 0
    }

    return [pscustomobject]@{
        Path         = $Item.FullName
        Name         = $Item.Name
        Length       = [long]$Item.Length
        Launch       = $Launch
        LaunchSource = $LaunchSource
        Approximate  = $Approximate
        Ref          = [string]$Ref
        ScanTitle    = [string]$ScanTitle
        LaunchNote   = [string]$LaunchNote
        FileCreated  = $Item.CreationTime
        Network      = $Network
        Sampled      = $Sampled
        ReadError    = $ReadError
        Deferred     = $Deferred
    }
}

function Test-QualysCloudPlaceholder {
    # True for a OneDrive "Files On-Demand" file that is not on this computer yet. Reading it makes Windows download all of it.
    param(
        [Parameter(Mandatory)]
        [System.IO.FileInfo]$Item
    )

    try {
        $attributes = [int]$Item.Attributes

        # 0x1000 Offline, 0x40000 RecallOnOpen, 0x400000 RecallOnDataAccess
        return (($attributes -band 0x1000) -ne 0) -or (($attributes -band 0x40000) -ne 0) -or (($attributes -band 0x400000) -ne 0)
    }
    catch {
        return $false
    }
}

# A cloud-only file bigger than this is not read for the status line in the window (that would download it and freeze the window).
$Script:QualysCloudDeferBytes = 20971520

function Get-QualysCsvQuickInfo {
    <#
        Finds the scan launch date/time and the network type of a CSV by reading only the start of the file.
        Launch date/time comes from the first source that has one:
          1. The Qualys scan list, remembered when this script downloaded the file (the file size must still match).
          2. A launch or start line in the header block above the IP,DNS header.
          3. The earliest "Start time" in the Host Scan Time results (QID 45038), which is when the first host started
             scanning. This is a little later than the real launch (marked Approximate) and, for a large file, is only
             the earliest start in the part that was read. The full check of every row replaces it when the workbook is built.
        A date that is not plausible (before 2000 or more than two days ahead) is ignored and noted.
        Results are cached per file (path, size, and last-write time).
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    $item = Get-Item -LiteralPath $Path -ErrorAction Stop
    $cacheKey = "{0}|{1}|{2}" -f $item.FullName.ToLowerInvariant(), $item.Length, $item.LastWriteTimeUtc.Ticks

    if ($Script:QualysQuickInfoCache.ContainsKey($cacheKey)) {
        return $Script:QualysQuickInfoCache[$cacheKey]
    }

    $launch = $null
    $source = ""
    $approximate = $false
    $ref = ""
    $scanTitle = ""
    $note = ""
    $ipSet = New-Object 'System.Collections.Generic.HashSet[string]'
    $sampled = $false
    $readError = $null

    # 1. Remembered from the Qualys scan list.
    try {
        $remembered = Find-QualysLaunchRecord -Path $item.FullName -Length ([long]$item.Length)

        if ($null -ne $remembered) {
            if (Test-QualysLaunchPlausible -Time $remembered.Launch) {
                $launch = $remembered.Launch
                $source = "Qualys scan list"

                if ($remembered.Moved) {
                    $source += ", file was moved"
                }
            }
            else {
                $note = "The remembered launch time was not plausible and was ignored."
            }

            $ref = $remembered.Ref
            $scanTitle = $remembered.Title
        }
    }
    catch {
        $launch = $null
    }

    # A large file that is only in the cloud is not read here. Reading it would make OneDrive download all of it while the window waits.
    # Its details are worked out from every row when the workbook is built (the file is read then anyway).
    $deferred = ($item.Length -gt $Script:QualysCloudDeferBytes) -and (Test-QualysCloudPlaceholder -Item $item)

    # Read the start of the file.
    $text = ""
    $stream = $null
    $reader = $null

    try {
        if ($deferred) {
            throw "DEFERRED"
        }

        $stream = New-Object System.IO.FileStream($item.FullName, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::UTF8, $true)

        $maxChars = [int]$Script:QualysQuickInfoMaxChars
        $buffer = New-Object char[] $maxChars
        $total = 0

        while ($total -lt $maxChars) {
            $got = $reader.Read($buffer, $total, ($maxChars - $total))

            if ($got -le 0) {
                break
            }

            $total += $got
        }

        $sampled = -not $reader.EndOfStream
        $text = [System.String]::new($buffer, 0, $total)
    }
    catch {
        if ($_.Exception.Message -ne "DEFERRED") {
            $readError = $_.Exception.Message
        }

        $text = ""
    }
    finally {
        if ($null -ne $reader) { $reader.Dispose() }
        if ($null -ne $stream) { $stream.Dispose() }
    }

    if ($text.Length -gt 0) {
        # 2. A launch or start line in the header block (the lines above the IP,DNS header).
        if ($null -eq $launch) {
            $headerMatch = [regex]::Match($text, ('(?mi)' + $Script:QualysHeaderLinePattern))

            if ($headerMatch.Success -and $headerMatch.Index -gt 0) {
                $blockLength = [Math]::Min($headerMatch.Index, 65536)
                $blockText = $text.Substring(0, $blockLength)

                foreach ($line in ($blockText -split "`r?`n")) {
                    $keyValue = [regex]::Match($line, '^\s*"?([^",]*)"?\s*,\s*"?(.*?)"?\s*$')

                    if (-not $keyValue.Success) {
                        continue
                    }

                    $keyText = $keyValue.Groups[1].Value

                    # A launch or start line, but not a report time, an end time, or a duration.
                    if ($keyText -notmatch '(?i)\b(launch(ed)?|start(ed)?)\b' -or $keyText -match '(?i)\b(report|generat\w*|end(ed)?|finish(ed)?|complet\w*|duration)\b') {
                        continue
                    }

                    $valueText = $keyValue.Groups[2].Value
                    $parsed = ConvertFrom-QualysDateText -Text $valueText -AssumeUtc

                    if ($null -eq $parsed) {
                        continue
                    }

                    if (Test-QualysLaunchPlausible -Time $parsed) {
                        $launch = $parsed
                        $source = "CSV header: " + $keyText.Trim()

                        # Qualys API output is in UTC. A date with no time zone is read as UTC, and the label says so.
                        if (-not (Test-QualysDateTextHasZone -Text $valueText)) {
                            $source += ", no time zone given, read as UTC"
                        }

                        break
                    }

                    $note = "The date in the CSV header line '{0}' was not plausible and was ignored." -f $keyText.Trim()
                }
            }
        }

        # 3. The earliest host start time in the Host Scan Time results.
        if ($null -eq $launch) {
            $startRegex = New-Object System.Text.RegularExpressions.Regex('Start time:\s*((?:[A-Za-z]{3},?\s+)?[A-Za-z]{3}\s+\d{1,2}\s+\d{4},?\s+\d{1,2}:\d{2}:\d{2}\s*GMT)')
            $startMatch = $startRegex.Match($text)
            $earliest = $null

            while ($startMatch.Success) {
                $parsed = ConvertFrom-QualysDateText -Text $startMatch.Groups[1].Value

                if ($null -ne $parsed -and (Test-QualysLaunchPlausible -Time $parsed) -and ($null -eq $earliest -or $parsed -lt $earliest)) {
                    $earliest = $parsed
                }

                $startMatch = $startMatch.NextMatch()
            }

            if ($null -ne $earliest) {
                $launch = $earliest
                $approximate = $true

                if ($sampled) {
                    $source = "Host Scan Time, earliest start in the first part of the file"
                }
                else {
                    $source = "Host Scan Time, earliest host start"
                }
            }
        }

        # IP addresses at the start of data rows (IPv4 only for this quick estimate; the full check uses every row).
        $ipRegex = New-Object System.Text.RegularExpressions.Regex('(?m)^"?(\d{1,3}(?:\.\d{1,3}){3})"?,')
        $ipMatch = $ipRegex.Match($text)

        while ($ipMatch.Success) {
            [void]$ipSet.Add($ipMatch.Groups[1].Value)
            $ipMatch = $ipMatch.NextMatch()
        }
    }

    $info = New-QualysInfo `
        -Item $item `
        -Launch $launch `
        -LaunchSource $source `
        -Approximate $approximate `
        -Ref $ref `
        -ScanTitle $scanTitle `
        -LaunchNote $note `
        -Network (Get-QualysNetworkProfileFromIps -Ips $ipSet) `
        -Sampled $sampled `
        -ReadError $readError `
        -Deferred $deferred

    $Script:QualysQuickInfoCache[$cacheKey] = $info

    return $info
}

function Update-QualysInfoFromRows {
    <#
        Improves the quick result with every row of the parsed CSV. A launch time that came from the Qualys scan list or
        the CSV header is kept. A launch time from the Host Scan Time results (or none at all) is replaced by the earliest
        host start found in all rows, so a large file is no longer judged by its first few megabytes.
        Returns a new object; the cached quick result is not changed.
    #>
    param(
        [AllowNull()][object]$Info,
        [Parameter(Mandatory)][System.IO.FileInfo]$File,
        [Parameter(Mandatory)][object]$Rows
    )

    if ($null -eq $Info) {
        $Info = New-QualysInfo -Item $File -Launch $null
    }

    $keepLaunch = ($null -ne $Info.Launch) -and (-not $Info.Approximate)

    if ($keepLaunch) {
        return (New-QualysInfo -Item $File -Launch $Info.Launch -LaunchSource $Info.LaunchSource -Approximate $false -Ref $Info.Ref -ScanTitle $Info.ScanTitle -LaunchNote $Info.LaunchNote -Network $Info.Network -Sampled $false -ReadError $Info.ReadError)
    }

    # Find the QID and Results columns from the header, with the standard positions as a fallback.
    $qidIndex = 5
    $resultsIndex = 21

    if ($Rows.Count -gt 0) {
        $header = $Rows[0]

        for ($c = 0; $c -lt $header.Length; $c++) {
            $name = ([string]$header[$c]).Trim()

            if ($name -ieq "QID") { $qidIndex = $c }
            if ($name -ieq "Results") { $resultsIndex = $c }
        }
    }

    $startRegex = New-Object System.Text.RegularExpressions.Regex('Start time:\s*((?:[A-Za-z]{3},?\s+)?[A-Za-z]{3}\s+\d{1,2}\s+\d{4},?\s+\d{1,2}:\d{2}:\d{2}\s*GMT)')
    $earliest = $null
    $hostCount = 0

    for ($i = 1; $i -lt $Rows.Count; $i++) {
        $row = $Rows[$i]

        if ($row.Length -le $qidIndex -or $row.Length -le $resultsIndex) {
            continue
        }

        if ($row[$qidIndex] -ne "45038") {
            continue
        }

        $resultsText = $row[$resultsIndex]

        if ([string]::IsNullOrEmpty($resultsText)) {
            continue
        }

        $startMatch = $startRegex.Match($resultsText)

        if (-not $startMatch.Success) {
            continue
        }

        $parsed = ConvertFrom-QualysDateText -Text $startMatch.Groups[1].Value

        if ($null -eq $parsed -or -not (Test-QualysLaunchPlausible -Time $parsed)) {
            continue
        }

        $hostCount++

        if ($null -eq $earliest -or $parsed -lt $earliest) {
            $earliest = $parsed
        }
    }

    if ($null -eq $earliest) {
        return (New-QualysInfo -Item $File -Launch $null -LaunchSource "" -Approximate $false -Ref $Info.Ref -ScanTitle $Info.ScanTitle -LaunchNote $Info.LaunchNote -Network $Info.Network -Sampled $false -ReadError $Info.ReadError)
    }

    $sourceText = "Host Scan Time, earliest start of {0} host(s)" -f $hostCount

    return (New-QualysInfo -Item $File -Launch $earliest -LaunchSource $sourceText -Approximate $true -Ref $Info.Ref -ScanTitle $Info.ScanTitle -LaunchNote $Info.LaunchNote -Network $Info.Network -Sampled $false -ReadError $Info.ReadError)
}

function Get-QualysInfoLine {
    param(
        [Parameter(Mandatory)]
        [object]$Info
    )

    if ($null -ne $Info.Launch) {
        $suffix = ""

        if ($Info.Approximate) {
            $suffix = "; approximate, a little after the real launch"
        }

        return ("Launched: {0} ({1}{2})" -f (Format-QualysTimeText -Time $Info.Launch), $Info.LaunchSource, $suffix)
    }

    $text = "Launch date/time not found in the file."

    if (-not (Test-BlankText -Text $Info.LaunchNote)) {
        $text += " " + $Info.LaunchNote
    }

    return ("{0} File created: {1} (less reliable)" -f $text, (Format-QualysTimeText -Time $Info.FileCreated -AlwaysLocal))
}

# ------------------------------------------------------------
# Order of the two files
# ------------------------------------------------------------

function Get-LaunchOrderTimes {
    <#
        The two times that are compared. If both files have a launch time those are used. If either is missing, the file
        creation dates of BOTH files are used, so two different kinds of time are never compared with each other.
    #>
    param(
        [Parameter(Mandatory)][object]$CurrentInfo,
        [Parameter(Mandatory)][object]$PreviousInfo
    )

    if ($null -ne $CurrentInfo.Launch -and $null -ne $PreviousInfo.Launch) {
        return [pscustomobject]@{
            Basis    = "launch"
            Current  = [datetime]$CurrentInfo.Launch
            Previous = [datetime]$PreviousInfo.Launch
        }
    }

    return [pscustomobject]@{
        Basis    = "file created"
        Current  = [datetime]$CurrentInfo.FileCreated
        Previous = [datetime]$PreviousInfo.FileCreated
    }
}

function Get-LaunchOrderProblem {
    <#
        Returns $null when the prior month file is older than the current month file; otherwise the warning text
        (without the final question). Also reports two files that come from the same Qualys scan.
    #>
    param(
        [Parameter(Mandatory)][object]$CurrentInfo,
        [Parameter(Mandatory)][object]$PreviousInfo
    )

    $times = Get-LaunchOrderTimes -CurrentInfo $CurrentInfo -PreviousInfo $PreviousInfo
    $sameScan = (-not (Test-BlankText -Text $CurrentInfo.Ref)) -and (-not (Test-BlankText -Text $PreviousInfo.Ref)) -and ($CurrentInfo.Ref -eq $PreviousInfo.Ref)

    if ((-not $sameScan) -and ($times.Previous -lt $times.Current)) {
        return $null
    }

    $text = ""

    if ($sameScan) {
        $text = "Both files were downloaded from the same Qualys scan (reference {0}), so the comparison would show no changes.`r`n`r`n" -f $CurrentInfo.Ref
    }
    else {
        $text = "The prior month CSV does not appear to be older than the current month CSV.`r`n`r`n"
    }

    $text += "Prior month CSV:`r`n$($PreviousInfo.Name)`r`n$(Get-QualysInfoLine -Info $PreviousInfo)`r`n`r`n"
    $text += "Current month CSV:`r`n$($CurrentInfo.Name)`r`n$(Get-QualysInfoLine -Info $CurrentInfo)`r`n`r`n"
    $text += "The two files may be swapped, or one may be the wrong scan."

    if ($times.Basis -ne "launch") {
        $text += "`r`n`r`nAt least one file has no launch date/time that could be read, so the file creation dates of both files were compared instead. " +
            "Creation dates change when a file is copied or downloaded, so this may be a false alarm."
    }

    return $text
}

function Get-LaunchGapNote {
    # A console note (not a warning) when the two launch dates are far from a month apart. Returns $null when there is nothing to say.
    param(
        [Parameter(Mandatory)][object]$CurrentInfo,
        [Parameter(Mandatory)][object]$PreviousInfo
    )

    if ($null -eq $CurrentInfo.Launch -or $null -eq $PreviousInfo.Launch) {
        return $null
    }

    $days = ([datetime]$CurrentInfo.Launch - [datetime]$PreviousInfo.Launch).TotalDays

    if ($days -le 0) {
        return $null
    }

    if ($days -lt 7) {
        return ("The two scans were launched only {0:N1} days apart, which is short for a month-over-month comparison." -f $days)
    }

    if ($days -gt 100) {
        return ("The two scans were launched {0:N0} days apart, which is long for a month-over-month comparison." -f $days)
    }

    return $null
}

function Get-QualysScanOrderProblem {
    # Used by the Qualys picker: is the selected scan on the wrong side of the file already chosen for the other month?
    # Returns the warning text or $null. Nothing is said when the other file has no launch time.
    param(
        [Parameter(Mandatory)][ValidateSet("current", "prior")][string]$Role,
        [Parameter(Mandatory)][object]$Scan,
        [AllowNull()][object]$OtherInfo
    )

    if ($null -eq $OtherInfo) {
        return $null
    }

    $otherRole = "prior"

    if ($Role -eq "prior") {
        $otherRole = "current"
    }

    if (-not (Test-BlankText -Text $Scan.Ref) -and -not (Test-BlankText -Text $OtherInfo.Ref) -and $Scan.Ref -eq $OtherInfo.Ref) {
        return ("This is the same scan (reference {0}) as the file already chosen for the {1} month, so the comparison would show no changes." -f $Scan.Ref, $otherRole)
    }

    if ($null -eq $Scan.Launch -or $null -eq $OtherInfo.Launch) {
        return $null
    }

    $scanTime = [datetime]$Scan.Launch
    $otherTime = [datetime]$OtherInfo.Launch
    $wrong = $false
    $expected = "older"

    if ($Role -eq "prior" -and $scanTime -ge $otherTime) {
        $wrong = $true
    }

    if ($Role -eq "current") {
        $expected = "newer"

        if ($scanTime -le $otherTime) {
            $wrong = $true
        }
    }

    if (-not $wrong) {
        return $null
    }

    $text = "The selected scan should be the {0} month, so it should be {1} than the {2} month CSV, but it is not.`r`n`r`n" -f $Role, $expected, $otherRole
    $text += ("Selected scan: {0}`r`nLaunched: {1}`r`n`r`n" -f $Scan.Title, (Format-QualysTimeText -Time $scanTime))
    $text += ("{0} month CSV: {1}`r`n{2}" -f $otherRole, $OtherInfo.Name, (Get-QualysInfoLine -Info $OtherInfo))

    return $text
}

function Get-QualysSheetNames {
    <#
        Worksheet names for the two CSVs: the scan launch date (yyyyMMdd, local or UTC). A file without a launch date keeps its file name.
        If both scans were launched on the same day, the time is added (yyyyMMdd_HHmm) so the two names differ.
    #>
    param(
        [AllowNull()][object]$CurrentInfo,
        [AllowNull()][object]$PreviousInfo,
        [Parameter(Mandatory)][System.IO.FileInfo]$CurrentFile,
        [Parameter(Mandatory)][System.IO.FileInfo]$PreviousFile
    )

    $currentName = $CurrentFile.BaseName
    $previousName = $PreviousFile.BaseName
    $currentHasLaunch = ($null -ne $CurrentInfo -and $null -ne $CurrentInfo.Launch)
    $previousHasLaunch = ($null -ne $PreviousInfo -and $null -ne $PreviousInfo.Launch)

    # The date is the local date or the UTC date, following the "UTC dates" choice.
    if ($currentHasLaunch) {
        $currentName = Get-QualysDateText -Time $CurrentInfo.Launch -Format "yyyyMMdd"
    }

    if ($previousHasLaunch) {
        $previousName = Get-QualysDateText -Time $PreviousInfo.Launch -Format "yyyyMMdd"
    }

    if ($currentHasLaunch -and $previousHasLaunch -and $currentName -eq $previousName) {
        $currentName = Get-QualysDateText -Time $CurrentInfo.Launch -Format "yyyyMMdd_HHmm"
        $previousName = Get-QualysDateText -Time $PreviousInfo.Launch -Format "yyyyMMdd_HHmm"
    }

    return [pscustomobject]@{
        Current  = $currentName
        Previous = $previousName
    }
}

function Get-DefaultOutputFileName {
    <#
        The default name of the results workbook: Results_<launch date of the current CSV>-<run date and time>.xlsx,
        for example Results_20261104-20261207_1903.xlsx.
        The launch date is the local date or the UTC date, following the "UTC dates" choice (the same date as the worksheet name).
        The run date and time (yyyyMMdd_HHmm) is local time and is the time the script pass started.
        Without a launch date the date part is "undated".
    #>
    param(
        [AllowNull()][object]$Info,
        [Parameter(Mandatory)][string]$RunStamp
    )

    $datePart = "undated"

    if ($null -ne $Info -and $null -ne $Info.Launch) {
        $datePart = Get-QualysDateText -Time $Info.Launch -Format "yyyyMMdd"
    }

    return ("Results_{0}-{1}.xlsx" -f $datePart, $RunStamp)
}

function Get-QualysFileStatus {
    <#
        Status of the file named in a path box, for the green check / red cross shown under it.
        Kind: Blank, Missing, NotCsv, Error, or Ok. Info is the quick check result when Kind is Ok.
    #>
    param(
        [AllowNull()]
        [string]$PathText
    )

    $clean = Get-CleanPathText -Text $PathText

    if (Test-BlankText -Text $clean) {
        return [pscustomobject]@{ Kind = "Blank"; Text = ""; Info = $null }
    }

    $isFile = $false
    $isFolder = $false

    try {
        $isFile = Test-Path -LiteralPath $clean -PathType Leaf
        $isFolder = Test-Path -LiteralPath $clean -PathType Container
    }
    catch {
        $isFile = $false
    }

    if (-not $isFile) {
        if ($isFolder) {
            return [pscustomobject]@{ Kind = "Missing"; Text = "That is a folder, not a file."; Info = $null }
        }

        return [pscustomobject]@{ Kind = "Missing"; Text = "File not found."; Info = $null }
    }

    $item = Get-Item -LiteralPath $clean -ErrorAction SilentlyContinue

    if ($null -eq $item) {
        return [pscustomobject]@{ Kind = "Error"; Text = "The file exists but could not be opened."; Info = $null }
    }

    if ($item.Extension.ToLowerInvariant() -ne ".csv") {
        return [pscustomobject]@{ Kind = "NotCsv"; Text = "File exists, but it is not a .csv file."; Info = $null }
    }

    $info = $null

    try {
        $info = Get-QualysCsvQuickInfo -Path $clean
    }
    catch {
        return [pscustomobject]@{ Kind = "Error"; Text = ("File exists, but it could not be read: {0}" -f $_.Exception.Message); Info = $null }
    }

    $parts = New-Object System.Collections.Generic.List[string]
    [void]$parts.Add("File found")
    [void]$parts.Add((Format-ByteCount -Bytes ([double]$item.Length)))

    if ($info.Deferred) {
        [void]$parts.Add("stored in the cloud only, not downloaded yet")

        if ($null -ne $info.Launch) {
            [void]$parts.Add(("launched {0} ({1})" -f (Format-QualysTimeText -Time $info.Launch), $info.LaunchSource))
        }

        [void]$parts.Add("launch date and network are read when the workbook is built")

        return [pscustomobject]@{ Kind = "Ok"; Text = ($parts -join " - "); Info = $info }
    }

    if ($null -ne $info.Launch) {
        $approx = ""

        if ($info.Approximate) {
            $approx = "; approximate"
        }

        [void]$parts.Add(("launched {0} ({1}{2})" -f (Format-QualysTimeText -Time $info.Launch), $info.LaunchSource, $approx))

        if ($null -ne (Get-QualysApproximateDateNote -Info $info)) {
            [void]$parts.Add("within an hour after midnight, so the real launch date may be the day before")
        }
    }
    else {
        [void]$parts.Add("launch date/time not found in the file")
    }

    if ($info.Network.Kind -ne "Unknown") {
        $networkText = "network: " + $info.Network.Text

        if ($info.Sampled) {
            $networkText += " (from the first part of the file)"
        }

        [void]$parts.Add($networkText)
    }

    return [pscustomobject]@{ Kind = "Ok"; Text = ($parts -join " - "); Info = $info }
}

# ------------------------------------------------------------
# Qualys API
# ------------------------------------------------------------

$Script:QualysPlatformChoices = @(
    "US Platform 1 - https://qualysapi.qualys.com",
    "US Platform 2 - https://qualysapi.qg2.apps.qualys.com",
    "US Platform 3 - https://qualysapi.qg3.apps.qualys.com",
    "EU Platform 1 - https://qualysapi.qualys.eu",
    "EU Platform 2 - https://qualysapi.qg2.apps.qualys.eu",
    "India Platform - https://qualysapi.qg1.apps.qualys.in",
    "Canada Platform - https://qualysapi.qg1.apps.qualys.ca"
)

# Where the CSV comes from. The first is the default. HTML, XML, and PDF always come from a report template.
$Script:QualysCsvSourceChoices = @(
    "Scan results download (recommended - same as Download > CSV on the scan in Qualys)",
    "Report from a template (needs Report Share)"
)

# Formats that can be downloaded, in the order they are processed and listed.
$Script:QualysFormats = @(
    [pscustomobject]@{ Key = "html"; Label = "HTML" },
    [pscustomobject]@{ Key = "xml";  Label = "XML" },
    [pscustomobject]@{ Key = "csv";  Label = "CSV" },
    [pscustomobject]@{ Key = "pdf";  Label = "PDF" }
)

# Formats that are selected when the scan picker opens.
$Script:QualysDefaultFormats = @("html", "xml", "csv")

# Answers that are held in memory (everything except file downloads) may not be larger than this (50 MB).
$Script:QualysMaxMemoryBytes = 52428800
$Script:QualysTlsReady = $false

function Get-QualysFormatLabel {
    param([string]$Key)

    foreach ($definition in $Script:QualysFormats) {
        if ($definition.Key -eq $Key) {
            return $definition.Label
        }
    }

    return $Key.ToUpperInvariant()
}

function Get-QualysSettingsPath {
    return (Join-Path -Path $env:APPDATA -ChildPath "CompareQualysCSVs\settings.json")
}

function Read-QualysSettings {
    # Only the platform, user name, days of scan history, CSV source, UTC dates choice, and template are remembered. The password is never saved.
    $settings = [pscustomobject]@{
        BaseUrl      = ""
        Username     = ""
        DaysBack     = 90
        TemplateText = ""
        CsvSource    = "ScanResults"
        UseUtcDates  = $false
    }

    try {
        $path = Get-QualysSettingsPath

        if (Test-Path -LiteralPath $path -PathType Leaf) {
            $saved = Get-Content -LiteralPath $path -Raw -ErrorAction Stop | ConvertFrom-Json

            foreach ($name in @("BaseUrl", "Username", "TemplateText")) {
                if ($null -ne $saved.PSObject.Properties[$name] -and $null -ne $saved.$name) {
                    $settings.$name = [string]$saved.$name
                }
            }

            # "Method" is the name used by an earlier version of this script.
            foreach ($name in @("CsvSource", "Method")) {
                if ($null -ne $saved.PSObject.Properties[$name] -and [string]$saved.$name -eq "Report") {
                    $settings.CsvSource = "Report"
                }
            }

            if ($null -ne $saved.PSObject.Properties["UseUtcDates"]) {
                $settings.UseUtcDates = [bool]$saved.UseUtcDates
            }

            if ($null -ne $saved.PSObject.Properties["DaysBack"]) {
                $days = 0

                if ([int]::TryParse([string]$saved.DaysBack, [ref]$days) -and $days -ge 1 -and $days -le 730) {
                    $settings.DaysBack = $days
                }
            }
        }
    }
    catch {
        # Saved settings are a convenience only.
    }

    return $settings
}

function Save-QualysSettings {
    param(
        [AllowNull()][string]$BaseUrl,
        [AllowNull()][string]$Username,
        [int]$DaysBack,
        [AllowNull()][string]$TemplateText,
        [string]$CsvSource = "ScanResults"
    )

    try {
        $path = Get-QualysSettingsPath
        $folder = [System.IO.Path]::GetDirectoryName($path)

        if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
            [void](New-Item -ItemType Directory -Path $folder -Force -ErrorAction Stop)
        }

        $data = [ordered]@{
            BaseUrl      = [string]$BaseUrl
            Username     = [string]$Username
            DaysBack     = $DaysBack
            TemplateText = [string]$TemplateText
            CsvSource    = $CsvSource
            UseUtcDates  = [bool]$Script:UseUtcDates
        }

        $data | ConvertTo-Json | Set-Content -LiteralPath $path -Encoding UTF8 -ErrorAction Stop
    }
    catch {
        # Saved settings are a convenience only.
    }
}

function Save-QualysDatePreference {
    # Remembers the "UTC dates" choice without changing the other saved settings.
    $current = Read-QualysSettings

    Save-QualysSettings -BaseUrl $current.BaseUrl -Username $current.Username -DaysBack ([int]$current.DaysBack) -TemplateText $current.TemplateText -CsvSource $current.CsvSource
}

function Get-QualysBaseUrl {
    <#
        Turns what is in the platform box into a safe base address: https://host (or https://host:port).
        The text is parsed as a real address, so tricks such as https://qualysapi.qualys.com@other.example (where the real
        host is the part after the @) are refused. Only https is accepted, so the credentials are never sent unencrypted.
    #>
    param([AllowNull()][string]$Text)

    $clean = Get-CleanPathText -Text $Text

    if (Test-BlankText -Text $clean) {
        throw "Choose or enter the Qualys API server URL."
    }

    $candidate = $null
    $match = [regex]::Match($clean, 'https?://\S+')

    if ($match.Success) {
        $candidate = $match.Value
    }
    elseif ($clean -match '^[A-Za-z0-9.-]+\.[A-Za-z]{2,}(:\d+)?(/\S*)?$') {
        $candidate = "https://" + $clean
    }
    else {
        throw "The Qualys API server URL is not valid:`r`n`r`n$clean"
    }

    $uri = $null

    if (-not [System.Uri]::TryCreate($candidate, [System.UriKind]::Absolute, [ref]$uri)) {
        throw "The Qualys API server URL is not valid:`r`n`r`n$clean"
    }

    if ($uri.Scheme -ne "https") {
        throw "The Qualys API server URL must start with https:// so the credentials are not sent unencrypted."
    }

    if (-not [string]::IsNullOrEmpty($uri.UserInfo)) {
        throw "The Qualys API server URL contains a user name part (text before an @ sign). That is a common way to disguise another web site, so it is refused:`r`n`r`n$clean"
    }

    if ([string]::IsNullOrEmpty($uri.Host)) {
        throw "The Qualys API server URL has no host name:`r`n`r`n$clean"
    }

    $baseUrl = "https://" + $uri.Host

    if (-not $uri.IsDefaultPort) {
        $baseUrl += ":" + $uri.Port
    }

    return $baseUrl
}

function Test-QualysKnownHost {
    # Is the host a Qualys cloud address (qualys.com, qualys.eu, qualys.in, qualys.ca, or a sub-domain of them)?
    param([Parameter(Mandatory)][string]$BaseUrl)

    $uri = $null

    if (-not [System.Uri]::TryCreate($BaseUrl, [System.UriKind]::Absolute, [ref]$uri)) {
        return $false
    }

    $hostName = $uri.Host.ToLowerInvariant()

    foreach ($suffix in @("qualys.com", "qualys.eu", "qualys.in", "qualys.ca")) {
        if ($hostName -eq $suffix -or $hostName.EndsWith("." + $suffix)) {
            return $true
        }
    }

    return $false
}

function Get-QualysAuthHeader {
    param(
        [AllowNull()][string]$Username,
        [AllowNull()][string]$Password
    )

    if (Test-BlankText -Text $Username) {
        throw "Enter the Qualys user name."
    }

    if ($Username.Contains(":")) {
        throw "A Qualys user name cannot contain a colon (:). With basic authentication the colon separates the user name from the password."
    }

    if ([string]::IsNullOrEmpty($Password)) {
        throw "Enter the Qualys password."
    }

    $bytes = [System.Text.Encoding]::UTF8.GetBytes(("{0}:{1}" -f $Username.Trim(), $Password))
    return ("Basic " + [Convert]::ToBase64String($bytes))
}

function Get-QualysTemplateIdFromText {
    param([AllowNull()][string]$Text)

    if (Test-BlankText -Text $Text) {
        return $null
    }

    $match = [regex]::Match($Text, '\bID\s+(\d+)\b')

    if (-not $match.Success) {
        $match = [regex]::Match($Text, '^\s*(\d+)\s*$')
    }

    if ($match.Success) {
        return [int]$match.Groups[1].Value
    }

    return $null
}

function Format-ByteCount {
    param([double]$Bytes)

    $kilobyte = 1024.0
    $megabyte = 1048576.0
    $gigabyte = 1073741824.0

    if ($Bytes -ge $gigabyte) { return ("{0:N2} GB" -f ($Bytes / $gigabyte)) }
    if ($Bytes -ge $megabyte) { return ("{0:N1} MB" -f ($Bytes / $megabyte)) }
    if ($Bytes -ge $kilobyte) { return ("{0:N0} KB" -f ($Bytes / $kilobyte)) }

    return ("{0:N0} bytes" -f $Bytes)
}

function Format-ElapsedText {
    param([timespan]$Span)

    return ("{0}:{1:00}" -f [int][Math]::Floor($Span.TotalMinutes), $Span.Seconds)
}

function Send-QualysLog {
    param(
        [AllowNull()][scriptblock]$Log,
        [string]$Text
    )

    if ($null -ne $Log) {
        & $Log $Text
    }
}

function Get-QualysTextSnippet {
    param(
        [AllowNull()][string]$Text,
        [int]$MaxLength = 1500
    )

    if (Test-BlankText -Text $Text) {
        return ""
    }

    $trimmed = $Text.Trim()

    if ($trimmed.Length -gt $MaxLength) {
        $trimmed = $trimmed.Substring(0, $MaxLength) + " ... (shortened)"
    }

    return $trimmed
}

function ConvertTo-QualysSafeXml {
    <#
        Reads XML text from Qualys without trusting it. DTD processing is switched off (Ignore), so the DOCTYPE line that Qualys
        puts in its answers is skipped and no entity can expand or load anything; there is no resolver, and the size is limited.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Text
    )

    $clean = $Text.TrimStart([char]0xFEFF).TrimStart()

    $settings = New-Object System.Xml.XmlReaderSettings
    $settings.DtdProcessing = [System.Xml.DtdProcessing]::Ignore
    $settings.XmlResolver = $null
    $settings.MaxCharactersInDocument = 100000000
    $settings.MaxCharactersFromEntities = 1024

    $stringReader = New-Object System.IO.StringReader($clean)
    $reader = $null

    try {
        $reader = [System.Xml.XmlReader]::Create($stringReader, $settings)
        $xml = New-Object System.Xml.XmlDocument
        $xml.XmlResolver = $null
        $xml.Load($reader)

        return ,$xml
    }
    finally {
        if ($null -ne $reader) { $reader.Dispose() }
        $stringReader.Dispose()
    }
}

function Get-QualysErrorText {
    param([AllowNull()][string]$Body)

    if (Test-BlankText -Text $Body) {
        return ""
    }

    try {
        $xml = ConvertTo-QualysSafeXml -Text $Body

        $parts = New-Object System.Collections.Generic.List[string]
        $codeNode = $xml.SelectSingleNode("//CODE")
        $textNode = $xml.SelectSingleNode("//TEXT")

        if ($null -ne $codeNode -and -not (Test-BlankText -Text $codeNode.InnerText)) {
            [void]$parts.Add("Qualys error code " + $codeNode.InnerText.Trim())
        }

        if ($null -ne $textNode -and -not (Test-BlankText -Text $textNode.InnerText)) {
            [void]$parts.Add($textNode.InnerText.Trim())
        }

        if ($parts.Count -gt 0) {
            return ($parts -join ": ")
        }
    }
    catch {
        # Not XML; fall through to the raw text.
    }

    return (Get-QualysTextSnippet -Text $Body -MaxLength 300)
}

function ConvertTo-QualysXmlDocument {
    param(
        [AllowNull()][string]$Text,
        [Parameter(Mandatory)][string]$Context
    )

    if (Test-BlankText -Text $Text) {
        throw "Qualys returned an empty response ($Context)."
    }

    $xml = $null

    try {
        $xml = ConvertTo-QualysSafeXml -Text $Text
    }
    catch {
        throw ("Qualys returned a response that could not be read as XML ({0}):`r`n{1}" -f $Context, (Get-QualysTextSnippet -Text $Text -MaxLength 400))
    }

    # Qualys reports many errors as a SIMPLE_RETURN document that contains a CODE element.
    if ($xml.DocumentElement.Name -eq "SIMPLE_RETURN" -and $null -ne $xml.SelectSingleNode("//CODE")) {
        throw ("Qualys reported an error ({0}): {1}`r`nFull response from Qualys:`r`n{2}" -f $Context, (Get-QualysErrorText -Body $Text), (Get-QualysTextSnippet -Text $Text -MaxLength 1200))
    }

    return ,$xml
}

function Get-XmlText {
    param(
        [Parameter(Mandatory)][object]$Node,
        [Parameter(Mandatory)][string]$XPath
    )

    $child = $Node.SelectSingleNode($XPath)

    if ($null -eq $child -or $null -eq $child.InnerText) {
        return ""
    }

    return $child.InnerText.Trim()
}

function Wait-QualysSeconds {
    <#
        Waits while keeping the window responsive. The message is refreshed every quarter second with
        the elapsed time since -Since and a countdown to the next check.
    #>
    param(
        [int]$Seconds,
        [string]$Message,
        [AllowNull()][Nullable[datetime]]$Since = $null,
        [AllowNull()][scriptblock]$Pump
    )

    $end = (Get-Date).AddSeconds($Seconds)

    while ((Get-Date) -lt $end) {
        if ($null -ne $Pump) {
            $remaining = [int][Math]::Ceiling(($end - (Get-Date)).TotalSeconds)
            $text = $Message

            if ($null -ne $Since) {
                $text += ", " + (Format-ElapsedText -Span ((Get-Date) - $Since)) + " elapsed"
            }

            $text += " (next attempt in " + $remaining + " s)"

            if ([bool](& $Pump $text)) {
                throw $Script:QualysCancelMessage
            }
        }

        Start-Sleep -Milliseconds 250
    }
}

function Initialize-QualysTls {
    # Only TLS 1.2 (and TLS 1.3 where this Windows supports it) is allowed, and the server certificate's revocation status is checked.
    # The older "add TLS 1.2 to whatever is enabled" approach would leave SSL 3.0 and TLS 1.0 and 1.1 switched on.
    if ($Script:QualysTlsReady) {
        return
    }

    $protocols = [System.Net.SecurityProtocolType]::Tls12

    try {
        # 12288 is TLS 1.3. The conversion fails on a .NET version that does not know it; TLS 1.2 stays then.
        $protocols = [System.Net.SecurityProtocolType]([int]$protocols -bor 12288)
    }
    catch {
        $protocols = [System.Net.SecurityProtocolType]::Tls12
    }

    [System.Net.ServicePointManager]::SecurityProtocol = $protocols
    [System.Net.ServicePointManager]::CheckCertificateRevocationList = $true

    $Script:QualysTlsReady = $true
}

function Invoke-QualysHttpOnce {
    <#
        One HTTP call using HttpWebRequest with asynchronous reads, so the window stays responsive and the
        call can be stopped. Returns a result object instead of throwing for HTTP and network failures.
        The only things that throw are a user cancel (QualysCancelMessage) and programming errors.
        Result.NetworkError is a problem that may go away if the call is repeated.
        Result.Fatal is a problem that will not (a write error, an answer that is too large); it is never retried.
        Redirects are never followed, so the credentials can never be sent to another address.
        Timeouts:
          ResponseTimeoutSec - how long to wait for Qualys to start answering. A scan-results download can
                               make Qualys prepare a large file before it sends the first byte.
          StallTimeoutSec    - how long a transfer may go without receiving any data.
        There is no overall time limit, so a large download is never cut off while data is still arriving.
        While waiting and while receiving, -ProgressLabel is used to show live status.
    #>
    param(
        [Parameter(Mandatory)][string]$Uri,
        [Parameter(Mandatory)][string]$AuthHeader,
        [ValidateSet("GET", "POST")][string]$Method = "GET",
        [AllowNull()][string]$Body,
        [AllowNull()][string]$OutFile,
        [int]$ResponseTimeoutSec = 120,
        [int]$StallTimeoutSec = 120,
        [AllowNull()][string]$ProgressLabel,
        [AllowNull()][scriptblock]$Pump
    )

    $result = [pscustomobject]@{
        Status        = 0
        Text          = ""
        Bytes         = [long]0
        RateRemaining = ""
        ToWait        = ""
        Location      = ""
        NetworkError  = $null
        Fatal         = ""
    }

    $request = [System.Net.HttpWebRequest]::Create($Uri)
    $request.Method = $Method
    $request.UserAgent = "CompareQualysCSVs"
    $request.Accept = "*/*"
    $request.Timeout = 60000
    $request.AllowAutoRedirect = $false
    $request.ServicePoint.Expect100Continue = $false
    $request.AutomaticDecompression = [System.Net.DecompressionMethods]::GZip -bor [System.Net.DecompressionMethods]::Deflate
    $request.Headers.Add("X-Requested-With", "CompareQualysCSVs")
    $request.Headers.Add("Authorization", $AuthHeader)

    try {
        # Use the Windows proxy settings and the signed-in Windows account for proxy authentication.
        $request.Proxy = [System.Net.WebRequest]::GetSystemWebProxy()
        $request.Proxy.Credentials = [System.Net.CredentialCache]::DefaultCredentials
    }
    catch {
        # Fall back to the default proxy behavior.
    }

    $response = $null

    try {
        if ($Method -eq "POST") {
            $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes([string]$Body)
            $request.ContentType = "application/x-www-form-urlencoded"
            $request.ContentLength = $bodyBytes.Length
            $requestStream = $request.GetRequestStream()

            try {
                $requestStream.Write($bodyBytes, 0, $bodyBytes.Length)
            }
            finally {
                $requestStream.Close()
            }
        }

        $async = $request.BeginGetResponse($null, $null)
        $waitStarted = Get-Date
        $deadline = $waitStarted.AddSeconds($ResponseTimeoutSec)
        $lastWaitMessage = [datetime]::MinValue
        $timedOut = $false

        while (-not $async.IsCompleted) {
            $now = Get-Date

            if ($null -ne $Pump) {
                $waitMessage = $null

                if (-not (Test-BlankText -Text $ProgressLabel) -and ($now - $lastWaitMessage).TotalMilliseconds -ge 500) {
                    $lastWaitMessage = $now
                    $waitMessage = "{0}: waiting for Qualys to prepare the file, {1} elapsed" -f $ProgressLabel, (Format-ElapsedText -Span ($now - $waitStarted))
                }

                if ([bool](& $Pump $waitMessage)) {
                    $request.Abort()
                    throw $Script:QualysCancelMessage
                }
            }

            if ($now -gt $deadline) {
                $timedOut = $true
                $request.Abort()
                break
            }

            [void]$async.AsyncWaitHandle.WaitOne(200)
        }

        if ($timedOut) {
            $result.NetworkError = ("Qualys did not start answering within {0} seconds." -f $ResponseTimeoutSec)
            return $result
        }

        $response = $request.EndGetResponse($async)
    }
    catch {
        if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
            throw
        }

        $ex = $_.Exception

        if ($ex -is [System.Management.Automation.MethodInvocationException] -and $null -ne $ex.InnerException) {
            $ex = $ex.InnerException
        }

        if ($ex -is [System.Net.WebException] -and $null -ne $ex.Response) {
            # Qualys answered with an HTTP error status.
            $errorResponse = $ex.Response

            try {
                $result.Status = [int]$errorResponse.StatusCode
                $result.ToWait = [string]$errorResponse.Headers["X-RateLimit-ToWait-Sec"]
                $result.RateRemaining = [string]$errorResponse.Headers["X-RateLimit-Remaining"]
                $result.Location = [string]$errorResponse.Headers["Location"]

                $errorReader = New-Object System.IO.StreamReader($errorResponse.GetResponseStream())

                try {
                    $errorBuffer = New-Object char[] 65536
                    $errorCount = $errorReader.Read($errorBuffer, 0, $errorBuffer.Length)

                    if ($errorCount -gt 0) {
                        $result.Text = [System.String]::new($errorBuffer, 0, $errorCount)
                    }
                }
                finally {
                    $errorReader.Dispose()
                }
            }
            finally {
                $errorResponse.Close()
            }

            return $result
        }

        $result.NetworkError = $ex.Message
        return $result
    }

    $statusCode = [int]$response.StatusCode

    if ($statusCode -lt 200 -or $statusCode -ge 300) {
        # Not a success (for example a redirect, which is not followed). Only a small part of the answer is read, and it is
        # never written to the output file.
        try {
            $result.Status = $statusCode
            $result.ToWait = [string]$response.Headers["X-RateLimit-ToWait-Sec"]
            $result.RateRemaining = [string]$response.Headers["X-RateLimit-Remaining"]
            $result.Location = [string]$response.Headers["Location"]

            $smallReader = New-Object System.IO.StreamReader($response.GetResponseStream())

            try {
                $smallBuffer = New-Object char[] 65536
                $smallCount = $smallReader.Read($smallBuffer, 0, $smallBuffer.Length)

                if ($smallCount -gt 0) {
                    $result.Text = [System.String]::new($smallBuffer, 0, $smallCount)
                }
            }
            finally {
                $smallReader.Dispose()
            }
        }
        catch {
            # The status is what matters.
        }
        finally {
            $response.Close()
        }

        return $result
    }

    $stream = $null
    $target = $null
    $isMemory = [string]::IsNullOrEmpty($OutFile)

    # Create the output file first so a folder or permission problem is reported as such, not as a network error.
    if (-not $isMemory) {
        try {
            $target = New-Object System.IO.FileStream($OutFile, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        }
        catch {
            $response.Close()
            throw ("Could not create the file {0}: {1}" -f $OutFile, $_.Exception.Message)
        }
    }
    else {
        $target = New-Object System.IO.MemoryStream
    }

    try {
        $result.Status = $statusCode
        $result.RateRemaining = [string]$response.Headers["X-RateLimit-Remaining"]

        # A total (and a percentage) is only known when the server did not compress the data.
        $knownTotal = [long]0

        if ((Test-BlankText -Text ([string]$response.ContentEncoding)) -and [long]$response.ContentLength -gt 0) {
            $knownTotal = [long]$response.ContentLength
        }

        $memoryLimit = [long]$Script:QualysMaxMemoryBytes
        $stream = $response.GetResponseStream()
        $buffer = New-Object byte[] 65536
        $started = Get-Date
        $lastData = $started
        $lastReport = [datetime]::MinValue

        while ($true) {
            $readAsync = $stream.BeginRead($buffer, 0, $buffer.Length, $null, $null)

            while (-not $readAsync.IsCompleted) {
                if ($null -ne $Pump -and [bool](& $Pump $null)) {
                    $request.Abort()
                    throw $Script:QualysCancelMessage
                }

                if (((Get-Date) - $lastData).TotalSeconds -gt $StallTimeoutSec) {
                    $request.Abort()
                    throw "QUALYS-STALL"
                }

                [void]$readAsync.AsyncWaitHandle.WaitOne(200)
            }

            $count = $stream.EndRead($readAsync)

            if ($count -le 0) {
                break
            }

            # A write error (disk full, folder became read-only) is not a network problem and is not retried.
            $writeFailure = $null

            try {
                $target.Write($buffer, 0, $count)
            }
            catch {
                $writeFailure = $_.Exception.Message
            }

            if ($null -ne $writeFailure) {
                $result.Fatal = "Could not write the downloaded data to disk ({0}). Is the disk full, or is the folder read-only?" -f $writeFailure
                $request.Abort()
                break
            }

            $result.Bytes += $count
            $lastData = Get-Date

            if ($isMemory -and $result.Bytes -gt $memoryLimit) {
                $result.Fatal = "Qualys sent an answer larger than {0}, which is far more than any normal answer, so it was stopped." -f (Format-ByteCount -Bytes $memoryLimit)
                $request.Abort()
                break
            }

            if (($lastData - $lastReport).TotalMilliseconds -ge 250) {
                $lastReport = $lastData

                if ($null -ne $Pump) {
                    $message = $null

                    if (-not (Test-BlankText -Text $ProgressLabel)) {
                        $elapsed = $lastData - $started
                        $message = "{0}: {1}" -f $ProgressLabel, (Format-ByteCount -Bytes $result.Bytes)

                        if ($knownTotal -gt 0) {
                            $message += " of {0} ({1:N0}%)" -f (Format-ByteCount -Bytes $knownTotal), [Math]::Min(100, (100.0 * $result.Bytes / $knownTotal))
                        }

                        if ($elapsed.TotalSeconds -ge 1) {
                            $message += ", {0}/s" -f (Format-ByteCount -Bytes ($result.Bytes / $elapsed.TotalSeconds))
                        }

                        $message += ", " + (Format-ElapsedText -Span $elapsed) + " elapsed"
                    }

                    if ([bool](& $Pump $message)) {
                        $request.Abort()
                        throw $Script:QualysCancelMessage
                    }
                }
            }
        }

        if (Test-BlankText -Text $result.Fatal) {
            if ($target -is [System.IO.MemoryStream]) {
                $result.Text = [System.Text.Encoding]::UTF8.GetString($target.ToArray())
            }

            # A connection that closes early can look like a normal end of file. Compare with the size Qualys announced.
            # A small allowance (0.1% plus 1 KB) covers a size that was counted before compression, so a complete file is never rejected.
            if ($knownTotal -gt 0) {
                $allowance = [long]([Math]::Ceiling([double]$knownTotal * 0.001) + 1024)

                if ($result.Bytes -lt ($knownTotal - $allowance)) {
                    $result.NetworkError = ("The transfer ended early: received {0} of the {1} that Qualys announced." -f (Format-ByteCount -Bytes $result.Bytes), (Format-ByteCount -Bytes $knownTotal))
                }
            }
        }
    }
    catch {
        if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
            throw
        }

        if ($_.Exception.Message -eq "QUALYS-STALL") {
            $result.NetworkError = ("No data was received for {0} seconds, so the transfer was treated as stalled." -f $StallTimeoutSec)
        }
        else {
            $ex = $_.Exception

            if ($ex -is [System.Management.Automation.MethodInvocationException] -and $null -ne $ex.InnerException) {
                $ex = $ex.InnerException
            }

            $result.NetworkError = "The connection was interrupted: " + $ex.Message
        }
    }
    finally {
        if ($null -ne $target) { $target.Dispose() }
        if ($null -ne $stream) { $stream.Dispose() }
        if ($null -ne $response) { $response.Close() }
    }

    return $result
}

function Invoke-QualysRequest {
    param(
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$AuthHeader,
        [Parameter(Mandatory)][string]$Path,
        [ValidateSet("GET", "POST")][string]$Method = "GET",
        [hashtable]$Parameters = @{},
        [AllowNull()][string]$OutFile,
        [int]$ResponseTimeoutSec = 120,
        [int]$StallTimeoutSec = 120,
        [AllowNull()][string]$ProgressLabel,
        [AllowNull()][scriptblock]$Pump,
        [AllowNull()][scriptblock]$Log,
        [switch]$RetryNetwork
    )

    Initialize-QualysTls

    $uri = $BaseUrl.TrimEnd("/") + $Path

    $pairs = @(
        foreach ($key in $Parameters.Keys) {
            "{0}={1}" -f [uri]::EscapeDataString([string]$key), [uri]::EscapeDataString([string]$Parameters[$key])
        }
    )

    $queryText = $pairs -join "&"
    $callUri = $uri
    $bodyText = $null

    if ($Method -eq "GET" -and $pairs.Count -gt 0) {
        $callUri = $uri + "?" + $queryText
    }
    elseif ($Method -eq "POST") {
        $bodyText = $queryText
    }

    $maxNetworkAttempts = 1

    if ($RetryNetwork) {
        $maxNetworkAttempts = 3
    }

    $networkAttempts = 0
    $limitRetries = 0

    while ($true) {
        $result = Invoke-QualysHttpOnce `
            -Uri $callUri `
            -AuthHeader $AuthHeader `
            -Method $Method `
            -Body $bodyText `
            -OutFile $OutFile `
            -ResponseTimeoutSec $ResponseTimeoutSec `
            -StallTimeoutSec $StallTimeoutSec `
            -ProgressLabel $ProgressLabel `
            -Pump $Pump

        # A problem that repeating the call cannot fix.
        if (-not (Test-BlankText -Text $result.Fatal)) {
            throw $result.Fatal
        }

        if ($null -ne $result.NetworkError) {
            $networkAttempts++

            if ($networkAttempts -lt $maxNetworkAttempts) {
                Send-QualysLog -Log $Log -Text ("Connection problem: {0} Retrying in 5 seconds (attempt {1} of {2})." -f $result.NetworkError, ($networkAttempts + 1), $maxNetworkAttempts)
                Wait-QualysSeconds -Seconds 5 -Message "Connection problem; retrying" -Pump $Pump
                continue
            }

            throw ("Could not complete the request to Qualys. {0}" -f $result.NetworkError)
        }

        if ($result.Status -ge 200 -and $result.Status -lt 300) {
            return $result
        }

        # Redirects are not followed, so the credentials are never sent anywhere else.
        if ($result.Status -in @(301, 302, 303, 307, 308)) {
            $target = Get-QualysTextSnippet -Text $result.Location -MaxLength 200
            throw ("Qualys answered with a redirect (HTTP {0}) to '{1}'. For safety the script does not follow redirects, so your user name and password are never sent to another address. Check the platform address: it must be the API server (qualysapi...), not the web login address." -f $result.Status, $target)
        }

        # HTTP 409 means the concurrency or rate limit was reached. Wait the time Qualys asks for, then retry.
        if ($result.Status -eq 409 -and $limitRetries -lt 4) {
            $limitRetries++
            $waitSeconds = 20
            $parsedWait = 0

            if ([int]::TryParse($result.ToWait, [ref]$parsedWait) -and $parsedWait -gt 0) {
                $waitSeconds = $parsedWait + 1
            }

            if ($waitSeconds -gt 180) {
                throw ("The Qualys API limit was reached. Qualys says to wait {0} seconds before the next call, so try again later. {1}" -f $parsedWait, (Get-QualysErrorText -Body $result.Text))
            }

            Send-QualysLog -Log $Log -Text ("Qualys API limit reached. Waiting {0} seconds before retrying." -f $waitSeconds)
            Wait-QualysSeconds -Seconds $waitSeconds -Message "Qualys API limit reached; waiting to retry" -Pump $Pump
            continue
        }

        $detail = Get-QualysErrorText -Body $result.Text

        switch ($result.Status) {
            401 { throw ("Qualys rejected the user name or password (HTTP 401). {0}" -f $detail).Trim() }
            403 { throw ("This Qualys account is not allowed to use this API function (HTTP 403). {0}" -f $detail).Trim() }
            404 { throw ("The Qualys API server URL or API path was not found (HTTP 404). Check the platform URL; it must be the API server (qualysapi...), not the web login address. {0}" -f $detail).Trim() }
            409 { throw ("The Qualys API limit was reached (HTTP 409). {0}" -f $detail).Trim() }
            default { throw ("Qualys returned HTTP {0}. {1}" -f $result.Status, $detail).Trim() }
        }
    }
}

function Get-QualysScanList {
    param(
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$AuthHeader,
        [Parameter(Mandatory)][int]$DaysBack,
        [AllowNull()][scriptblock]$Pump,
        [AllowNull()][scriptblock]$Log
    )

    # Without a start date Qualys lists only the past 30 days, which is too short for a month-over-month comparison.
    $after = (Get-Date).ToUniversalTime().AddDays(-$DaysBack).ToString("yyyy-MM-dd'T'HH:mm:ss'Z'", [System.Globalization.CultureInfo]::InvariantCulture)

    $response = Invoke-QualysRequest `
        -BaseUrl $BaseUrl `
        -AuthHeader $AuthHeader `
        -Path "/api/2.0/fo/scan/" `
        -Method GET `
        -Parameters @{ action = "list"; state = "Finished"; launched_after_datetime = $after } `
        -ResponseTimeoutSec 180 `
        -RetryNetwork `
        -Pump $Pump `
        -Log $Log

    $xml = ConvertTo-QualysXmlDocument -Text $response.Text -Context "scan list"
    $scans = New-Object System.Collections.Generic.List[object]

    foreach ($node in $xml.SelectNodes("//SCAN_LIST/SCAN")) {
        $launchText = Get-XmlText -Node $node -XPath "LAUNCH_DATETIME"
        $launchLocal = $null

        try {
            $styles = [System.Globalization.DateTimeStyles]::AdjustToUniversal -bor [System.Globalization.DateTimeStyles]::AssumeUniversal
            # Qualys gives the launch time in UTC. It is kept as UTC.
            $launchLocal = [datetime]::Parse($launchText, [System.Globalization.CultureInfo]::InvariantCulture, $styles)
        }
        catch {
            $launchLocal = $null
        }

        [void]$scans.Add([pscustomobject]@{
            Title     = Get-XmlText -Node $node -XPath "TITLE"
            Ref       = Get-XmlText -Node $node -XPath "REF"
            Type      = Get-XmlText -Node $node -XPath "TYPE"
            Target    = Get-XmlText -Node $node -XPath "TARGET"
            Processed = Get-XmlText -Node $node -XPath "PROCESSED"
            Launch    = $launchLocal
        })
    }

    return @($scans | Sort-Object -Property @{ Expression = { if ($null -eq $_.Launch) { [datetime]::MinValue } else { $_.Launch } }; Descending = $true })
}

function Get-QualysScanTemplateChoices {
    param(
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$AuthHeader,
        [AllowNull()][scriptblock]$Pump,
        [AllowNull()][scriptblock]$Log
    )

    # The template list is part of the older Qualys API (/msp/) and only supports basic authentication.
    $response = Invoke-QualysRequest -BaseUrl $BaseUrl -AuthHeader $AuthHeader -Path "/msp/report_template_list.php" -Method GET -RetryNetwork -Pump $Pump -Log $Log
    $xml = ConvertTo-QualysXmlDocument -Text $response.Text -Context "report template list"

    $choices = New-Object System.Collections.Generic.List[string]

    foreach ($node in $xml.SelectNodes("//*[ID and TEMPLATE_TYPE]")) {
        if ((Get-XmlText -Node $node -XPath "TEMPLATE_TYPE") -ne "Scan") {
            continue
        }

        $id = Get-XmlText -Node $node -XPath "ID"
        $title = Get-XmlText -Node $node -XPath "TITLE"

        if ($id -match '^\d+$') {
            [void]$choices.Add(("{0} (ID {1})" -f $title, $id))
        }
    }

    return @($choices | Sort-Object)
}

# ------------------------------------------------------------
# File names for the downloaded formats
# ------------------------------------------------------------

function Get-QualysSuggestedBaseName {
    <#
        Builds a base file name (no extension) from part of the scan title and the scan launch date, for example
        "October External_20261002". Characters that Windows does not allow in file names are removed.
    #>
    param([Parameter(Mandatory)][object]$Scan)

    $title = [string]$Scan.Title

    foreach ($invalid in [System.IO.Path]::GetInvalidFileNameChars()) {
        $title = $title.Replace([string]$invalid, " ")
    }

    $title = [regex]::Replace($title, '\s+', ' ').Trim().TrimEnd(".")

    if ($title.Length -gt 60) {
        $title = $title.Substring(0, 60).Trim()
    }

    if (Test-BlankText -Text $title) {
        $title = "Qualys scan"
    }

    $datePart = "undated"

    if ($null -ne $Scan.Launch) {
        # The local date or the UTC date, following the "UTC dates" choice.
        $datePart = Get-QualysDateText -Time $Scan.Launch -Format "yyyyMMdd"
    }

    return ("{0}_{1}" -f $title, $datePart)
}

function Test-QualysReservedFileName {
    # Windows does not allow these names (with or without an extension) for files or folders.
    param([AllowNull()][string]$Name)

    if (Test-BlankText -Text $Name) {
        return $false
    }

    return [bool]([regex]::IsMatch($Name.Trim(), '^(?i)(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\..*)?$'))
}

function Get-QualysBaseNameFromText {
    # Removes a file extension the user may have typed, so the same base name works for every format.
    param([AllowNull()][string]$Text)

    $name = Get-CleanPathText -Text $Text

    foreach ($extension in @(".csv", ".xml", ".pdf", ".html", ".htm", ".zip")) {
        if ($name.EndsWith($extension, [System.StringComparison]::OrdinalIgnoreCase)) {
            $name = $name.Substring(0, $name.Length - $extension.Length)
            break
        }
    }

    return $name.Trim().TrimEnd(".")
}

function Get-QualysTargetPath {
    param(
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$BaseName,
        [Parameter(Mandatory)][string]$FormatKey,
        [string]$HtmlKind = "zip"
    )

    $fileName = $BaseName

    switch ($FormatKey) {
        "csv"  { $fileName = $BaseName + ".csv" }
        "xml"  { $fileName = $BaseName + ".xml" }
        "pdf"  { $fileName = $BaseName + ".pdf" }
        "html" {
            if ($HtmlKind -eq "html") {
                $fileName = $BaseName + ".html"
            }
            else {
                $fileName = $BaseName + "_html.zip"
            }
        }
    }

    return (Join-Path -Path $Folder -ChildPath $fileName)
}

function Get-QualysHtmlFolderPath {
    param(
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$BaseName
    )

    return (Join-Path -Path $Folder -ChildPath ($BaseName + "_html"))
}

function Get-QualysTempPath {
    param(
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$BaseName,
        [Parameter(Mandatory)][string]$FormatKey
    )

    return (Join-Path -Path $Folder -ChildPath ("{0}.{1}.download" -f $BaseName, $FormatKey))
}

# ------------------------------------------------------------
# Checking downloaded files
# ------------------------------------------------------------

function Read-QualysFileBytes {
    # Reads the first or last bytes of a file without loading the whole file. Shared access so it works while the file is open elsewhere.
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][ValidateSet("Head", "Tail")][string]$Part,
        [Parameter(Mandatory)][int]$Count
    )

    $stream = New-Object System.IO.FileStream($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)

    try {
        $length = [long]$stream.Length
        $take = [int][Math]::Min([long]$Count, $length)
        $buffer = New-Object byte[] $take

        if ($Part -eq "Tail") {
            [void]$stream.Seek($length - $take, [System.IO.SeekOrigin]::Begin)
        }

        $read = 0

        while ($read -lt $take) {
            $got = $stream.Read($buffer, $read, $take - $read)

            if ($got -le 0) {
                break
            }

            $read += $got
        }

        if ($read -lt $take) {
            $trimmed = New-Object byte[] $read
            [System.Array]::Copy($buffer, $trimmed, $read)
            return ,$trimmed
        }

        return ,$buffer
    }
    finally {
        $stream.Dispose()
    }
}

function ConvertFrom-QualysBytes {
    param([Parameter(Mandatory)][AllowEmptyCollection()][byte[]]$Bytes)

    return [System.Text.Encoding]::UTF8.GetString($Bytes).TrimStart([char]0xFEFF)
}

function Get-QualysXmlErrorFromText {
    # A Qualys error answer is a small SIMPLE_RETURN XML document with a CODE element. Returns the error text, or $null.
    param([AllowNull()][string]$Text)

    if (Test-BlankText -Text $Text) {
        return $null
    }

    if ($Text -match '<SIMPLE_RETURN' -and $Text -match '<CODE>') {
        return (Get-QualysErrorText -Body $Text)
    }

    return $null
}

function Get-QualysXmlRootName {
    # Finds the name of the root element, skipping the XML declaration, comments, and DOCTYPE.
    param([AllowNull()][string]$HeadText)

    if (Test-BlankText -Text $HeadText) {
        return ""
    }

    $options = [System.Text.RegularExpressions.RegexOptions]::Singleline
    $text = [regex]::Replace($HeadText, '<\?.*?\?>', '', $options)
    $text = [regex]::Replace($text, '<!--.*?-->', '', $options)
    $text = [regex]::Replace($text, '<!DOCTYPE[^>\[]*(\[.*?\])?\s*>', '', $options)

    $match = [regex]::Match($text, '<([A-Za-z_][\w.\-:]*)')

    if ($match.Success) {
        return $match.Groups[1].Value
    }

    return ""
}

function Get-QualysHtmlKind {
    # A Qualys HTML report is normally a ZIP file. Returns "zip", "html", or "unknown".
    param([Parameter(Mandatory)][string]$Path)

    $head = Read-QualysFileBytes -Path $Path -Part Head -Count 4096

    if ($head.Length -ge 2 -and $head[0] -eq 0x50 -and $head[1] -eq 0x4B) {
        return "zip"
    }

    $text = (ConvertFrom-QualysBytes -Bytes $head).TrimStart()

    if ($text.StartsWith("<") -and $text -match '(?i)<html|<!doctype html|<head|<body') {
        return "html"
    }

    return "unknown"
}

function Get-QualysDownloadProblem {
    <#
        Returns $null when the downloaded file looks right for its kind; otherwise a message explaining why not.
        Kinds: csv, xml, pdf, zip (an HTML report ZIP), html (a single HTML page).
        Only the start and end of the file are read, so this stays fast for very large downloads.
    #>
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][ValidateSet("csv", "xml", "pdf", "zip", "html")][string]$Kind
    )

    $item = Get-Item -LiteralPath $Path -ErrorAction Stop

    if ($item.Length -eq 0) {
        return "Qualys returned an empty file (0 bytes)."
    }

    $head = Read-QualysFileBytes -Path $Path -Part Head -Count 8192
    $headText = (ConvertFrom-QualysBytes -Bytes $head).TrimStart()
    $isZip = ($head.Length -ge 2 -and $head[0] -eq 0x50 -and $head[1] -eq 0x4B)

    # Qualys sends an error as a small XML answer instead of the file.
    if ($headText.StartsWith("<") -and $item.Length -lt 100000) {
        $errorText = Get-QualysXmlErrorFromText -Text $headText

        if ($null -ne $errorText) {
            return ("Qualys returned an error instead of the file: {0}`r`nFull response from Qualys:`r`n{1}" -f $errorText, (Get-QualysTextSnippet -Text $headText -MaxLength 1500))
        }
    }

    switch ($Kind) {
        "csv" {
            if ($isZip) {
                return "Qualys returned a ZIP file instead of a CSV."
            }

            if ($headText.StartsWith("<")) {
                return ("Qualys returned XML or HTML instead of a CSV. It starts with:`r`n{0}" -f (Get-QualysTextSnippet -Text $headText -MaxLength 300))
            }

            $format = Test-QualysCsvFormat -Path $Path

            if (-not [string]::IsNullOrEmpty($format.Error)) {
                return "The downloaded file could not be read: $($format.Error)"
            }

            if (-not $format.IsValid) {
                $previewText = "(empty)"

                if ($format.Preview.Count -gt 0) {
                    $previewText = ($format.Preview -join "`r`n")
                }

                return "The downloaded file does not contain the expected header line beginning with IP,DNS.`r`n`r`nFirst lines of the file:`r`n$previewText"
            }
        }

        "xml" {
            if ($isZip) {
                return "Qualys returned a ZIP file instead of an XML file."
            }

            if (-not $headText.StartsWith("<")) {
                return ("The file does not look like XML. It starts with:`r`n{0}" -f (Get-QualysTextSnippet -Text $headText -MaxLength 300))
            }

            $rootName = Get-QualysXmlRootName -HeadText $headText

            if (-not (Test-BlankText -Text $rootName)) {
                $tail = ConvertFrom-QualysBytes -Bytes (Read-QualysFileBytes -Path $Path -Part Tail -Count 16384)

                if ($tail.IndexOf(("</" + $rootName + ">"), [System.StringComparison]::Ordinal) -lt 0) {
                    return ("The XML file looks incomplete: the closing </{0}> tag was not found at the end of the file." -f $rootName)
                }
            }
        }

        "pdf" {
            if ($isZip) {
                return "Qualys returned a ZIP file instead of a PDF."
            }

            if (-not $headText.StartsWith("%PDF-")) {
                return ("The file does not look like a PDF. It starts with:`r`n{0}" -f (Get-QualysTextSnippet -Text $headText -MaxLength 200))
            }

            $tail = ConvertFrom-QualysBytes -Bytes (Read-QualysFileBytes -Path $Path -Part Tail -Count 8192)

            if ($tail.IndexOf("%%EOF", [System.StringComparison]::Ordinal) -lt 0) {
                return "The PDF looks incomplete: the end-of-file marker was not found."
            }
        }

        "zip" {
            if (-not $isZip) {
                return ("The file is not a ZIP file. It starts with:`r`n{0}" -f (Get-QualysTextSnippet -Text $headText -MaxLength 200))
            }

            $zip = $null

            try {
                $zip = [System.IO.Compression.ZipFile]::OpenRead($Path)

                if ($zip.Entries.Count -eq 0) {
                    return "The HTML report ZIP is empty."
                }
            }
            catch {
                return ("The HTML report ZIP could not be opened (it may be incomplete): {0}" -f $_.Exception.Message)
            }
            finally {
                if ($null -ne $zip) { $zip.Dispose() }
            }
        }

        "html" {
            if ($headText -notmatch '(?i)<html|<!doctype html|<head|<body') {
                return ("The file does not look like an HTML page. It starts with:`r`n{0}" -f (Get-QualysTextSnippet -Text $headText -MaxLength 200))
            }
        }
    }

    return $null
}

# ------------------------------------------------------------
# Saving downloaded files
# ------------------------------------------------------------

# An HTML report is a few megabytes at most. These limits stop a damaged or hostile ZIP (a "zip bomb") from filling the disk.
$Script:QualysMaxZipEntries = 50000
$Script:QualysMaxZipBytes = 2147483648

function Expand-QualysHtmlZip {
    <#
        Unzips an HTML report into a folder. The files are extracted into a temporary folder first and only moved
        into place when everything was extracted. Entries that would be written outside the folder are rejected, and so is a ZIP
        with too many files or too much data when unpacked. The ZIP is deleted after a complete extraction.
    #>
    param(
        [Parameter(Mandatory)][string]$ZipPath,
        [Parameter(Mandatory)][string]$FolderPath,
        [AllowNull()][scriptblock]$Pump,
        [AllowNull()][scriptblock]$Log
    )

    $tempFolder = $FolderPath + ".extracting"

    if (Test-Path -LiteralPath $tempFolder) {
        Remove-Item -LiteralPath $tempFolder -Recurse -Force -ErrorAction Stop
    }

    [void](New-Item -ItemType Directory -Path $tempFolder -Force -ErrorAction Stop)

    $tempFull = [System.IO.Path]::GetFullPath($tempFolder).TrimEnd('\') + '\'
    $zip = $null
    $count = 0
    $completed = $false

    try {
        $zip = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
        $total = $zip.Entries.Count

        if ($total -gt $Script:QualysMaxZipEntries) {
            throw ("The ZIP holds {0:N0} entries, more than the {1:N0} allowed, so it was not unpacked." -f $total, $Script:QualysMaxZipEntries)
        }

        $unpackedBytes = [long]0

        foreach ($entry in $zip.Entries) {
            $unpackedBytes += [long]$entry.Length
        }

        if ($unpackedBytes -gt $Script:QualysMaxZipBytes) {
            throw ("The ZIP would unpack to {0}, more than the {1} allowed, so it was not unpacked." -f (Format-ByteCount -Bytes $unpackedBytes), (Format-ByteCount -Bytes $Script:QualysMaxZipBytes))
        }

        foreach ($entry in $zip.Entries) {
            # Folder entries have no file name.
            if ([string]::IsNullOrEmpty($entry.Name)) {
                continue
            }

            $destination = [System.IO.Path]::GetFullPath((Join-Path -Path $tempFolder -ChildPath $entry.FullName))

            if (-not $destination.StartsWith($tempFull, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw ("The ZIP contains a file path that points outside the folder: {0}" -f $entry.FullName)
            }

            $parent = [System.IO.Path]::GetDirectoryName($destination)

            if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
                [void](New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop)
            }

            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $destination, $true)
            $count++

            if ($null -ne $Pump -and ($count % 10) -eq 1) {
                if ([bool](& $Pump ("Unzipping the HTML report: file {0} of {1}" -f $count, $total))) {
                    throw $Script:QualysCancelMessage
                }
            }
        }

        if ($count -eq 0) {
            throw "The HTML report ZIP did not contain any files."
        }

        $completed = $true
    }
    finally {
        if ($null -ne $zip) { $zip.Dispose() }

        if (-not $completed -and (Test-Path -LiteralPath $tempFolder)) {
            Remove-Item -LiteralPath $tempFolder -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    if (Test-Path -LiteralPath $FolderPath) {
        Remove-Item -LiteralPath $FolderPath -Recurse -Force -ErrorAction Stop
    }

    Move-Item -LiteralPath $tempFolder -Destination $FolderPath -ErrorAction Stop
    Remove-Item -LiteralPath $ZipPath -Force -ErrorAction SilentlyContinue

    Send-QualysLog -Log $Log -Text ("Unzipped {0} file(s) into {1} and removed the ZIP." -f $count, $FolderPath)

    return $FolderPath
}

function Complete-QualysDownload {
    <#
        Checks the temporary file for its format, moves it to its final name, and records the scan's launch time.
        The launch time is remembered for CSV files (so the order check and worksheet names can use it) and is also used
        as the file's creation and last-write time so the newest / next-oldest file suggestions follow scan order.
        An HTML report ZIP can be unzipped into a folder.
    #>
    param(
        [Parameter(Mandatory)][string]$TempPath,
        [Parameter(Mandatory)][string]$FormatKey,
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$BaseName,
        [Parameter(Mandatory)][object]$Scan,
        [Parameter(Mandatory)][string]$FailurePrefix,
        [Parameter(Mandatory)][long]$Bytes,
        [Parameter(Mandatory)][datetime]$StartedAt,
        [bool]$Unzip = $false,
        [AllowNull()][scriptblock]$Pump,
        [AllowNull()][scriptblock]$Log
    )

    $label = Get-QualysFormatLabel -Key $FormatKey

    if ($null -ne $Pump) {
        [void](& $Pump ("Checking the downloaded {0} file..." -f $label))
    }

    $kind = $FormatKey
    $htmlKind = "zip"

    if ($FormatKey -eq "html") {
        $htmlKind = Get-QualysHtmlKind -Path $TempPath

        if ($htmlKind -eq "unknown") {
            $htmlKind = "zip"
        }

        $kind = $htmlKind
    }

    $problem = Get-QualysDownloadProblem -Path $TempPath -Kind $kind

    if ($null -ne $problem) {
        throw ("{0}`r`n{1}" -f $FailurePrefix, $problem)
    }

    if ($FormatKey -eq "csv") {
        $format = Test-QualysCsvFormat -Path $TempPath
        Send-QualysLog -Log $Log -Text ("CSV check passed: header found on line {0} with {1} columns." -f $format.HeaderLine, @($format.HeaderFields).Count)
    }
    else {
        Send-QualysLog -Log $Log -Text ("{0} check passed ({1})." -f $label, (Format-ByteCount -Bytes $Bytes))
    }

    $targetPath = Get-QualysTargetPath -Folder $Folder -BaseName $BaseName -FormatKey $FormatKey -HtmlKind $htmlKind

    Move-Item -LiteralPath $TempPath -Destination $targetPath -Force -ErrorAction Stop

    # Remember the scan launch time for a CSV, so it is used for the order check and the worksheet name.
    if ($FormatKey -eq "csv" -and $null -ne $Scan.Launch) {
        try {
            $savedLength = [long](Get-Item -LiteralPath $targetPath).Length
            Save-QualysLaunchRecord -Path $targetPath -Launch ([datetime]$Scan.Launch) -Ref ([string]$Scan.Ref) -Title ([string]$Scan.Title) -Length $savedLength
            Send-QualysLog -Log $Log -Text ("Remembered the scan launch time ({0}) for this CSV." -f (Format-QualysTimeText -Time $Scan.Launch))
        }
        catch {
            Send-QualysLog -Log $Log -Text ("Could not remember the scan launch time: {0}" -f $_.Exception.Message)
        }
    }

    if ($null -ne $Scan.Launch) {
        try {
            $savedItem = Get-Item -LiteralPath $targetPath
            # Launch times are UTC; the UTC properties avoid any time zone or daylight saving conversion.
            $savedItem.CreationTimeUtc = (ConvertTo-QualysUtc -Time ([datetime]$Scan.Launch))
            $savedItem.LastWriteTimeUtc = (ConvertTo-QualysUtc -Time ([datetime]$Scan.Launch))
        }
        catch {
            Send-QualysLog -Log $Log -Text ("Could not set the file dates to the scan launch time: {0}" -f $_.Exception.Message)
        }
    }

    $resultPath = $targetPath

    if ($FormatKey -eq "html" -and $htmlKind -eq "zip" -and $Unzip) {
        try {
            $htmlFolder = Get-QualysHtmlFolderPath -Folder $Folder -BaseName $BaseName
            $resultPath = Expand-QualysHtmlZip -ZipPath $targetPath -FolderPath $htmlFolder -Pump $Pump -Log $Log
        }
        catch {
            if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
                throw
            }

            Send-QualysLog -Log $Log -Text ("The HTML report could not be unzipped ({0}). The ZIP was kept: {1}" -f $_.Exception.Message, $targetPath)
            $resultPath = $targetPath
        }
    }

    Send-QualysLog -Log $Log -Text ("Saved {0}: {1} ({2}). Time {3}." -f $label, $resultPath, (Format-ByteCount -Bytes $Bytes), (Format-ElapsedText -Span ((Get-Date) - $StartedAt)))

    return [pscustomobject]@{
        FormatKey = $FormatKey
        Path      = $resultPath
        Bytes     = $Bytes
    }
}

# ------------------------------------------------------------
# Scan results download (CSV)
# ------------------------------------------------------------

function Save-QualysScanResultsCsv {
    <#
        Downloads the scan results the same way as Download > CSV on the scan in the Qualys web interface:
        POST /api/2.0/fo/scan/  action=fetch  scan_ref=...  mode=extended  output_format=csv_extended
        Qualys prepares the file and then sends it. The transfer is streamed to a temporary file, checked, and moved into place.
        The Qualys scan results download supports CSV and JSON only.
    #>
    param(
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$AuthHeader,
        [Parameter(Mandatory)][object]$Scan,
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$BaseName,
        [Parameter(Mandatory)][string]$Role,
        [AllowNull()][scriptblock]$Pump,
        [AllowNull()][scriptblock]$Log
    )

    $overallStart = Get-Date
    $tempPath = Get-QualysTempPath -Folder $Folder -BaseName $BaseName -FormatKey "csv"

    $context = "Scan: '{0}'`r`nScan reference: {1}`r`nFormat: CSV`r`nMethod: scan results download (mode=extended, output_format=csv_extended)" -f $Scan.Title, $Scan.Ref

    Send-QualysLog -Log $Log -Text ("Requesting the CSV scan results for '{0}' (scan reference {1}). Qualys prepares the file before it starts sending it, which can take several minutes for a large scan." -f $Scan.Title, $Scan.Ref)

    try {
        $downloadedBytes = [long]0
        $downloadStart = Get-Date

        try {
            $download = Invoke-QualysRequest `
                -BaseUrl $BaseUrl `
                -AuthHeader $AuthHeader `
                -Path "/api/2.0/fo/scan/" `
                -Method POST `
                -Parameters @{
                    action        = "fetch"
                    scan_ref      = [string]$Scan.Ref
                    mode          = "extended"
                    output_format = "csv_extended"
                } `
                -OutFile $tempPath `
                -ResponseTimeoutSec 1800 `
                -StallTimeoutSec 180 `
                -ProgressLabel ("Downloading the {0} month CSV from Qualys" -f $Role) `
                -RetryNetwork `
                -Pump $Pump `
                -Log $Log

            $downloadedBytes = [long]$download.Bytes
        }
        catch {
            if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
                throw
            }

            throw ("Qualys could not provide the CSV scan results.`r`n{0}`r`nWhat went wrong: {1}" -f $context, $_.Exception.Message)
        }

        Send-QualysLog -Log $Log -Text ("Received {0} in {1}. Checking the file." -f (Format-ByteCount -Bytes $downloadedBytes), (Format-ElapsedText -Span ((Get-Date) - $downloadStart)))

        $failurePrefix = "The CSV download did not produce a usable file.`r`n{0}" -f $context

        return (Complete-QualysDownload `
            -TempPath $tempPath `
            -FormatKey "csv" `
            -Folder $Folder `
            -BaseName $BaseName `
            -Scan $Scan `
            -FailurePrefix $failurePrefix `
            -Bytes $downloadedBytes `
            -StartedAt $overallStart `
            -Pump $Pump `
            -Log $Log)
    }
    finally {
        if (Test-Path -LiteralPath $tempPath) {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
    }
}

# ------------------------------------------------------------
# Report from a template (HTML, XML, PDF, and optionally CSV)
# ------------------------------------------------------------

function Get-QualysReportFailureText {
    <#
        Builds the full explanation shown when Qualys finishes a report in a failed state (Canceled or Errors):
        report ID, scan, template, format, the final state, the Qualys message, every field Qualys returned in the status,
        and the raw report entry exactly as Qualys sent it.
    #>
    param(
        [Parameter(Mandatory)][string]$Role,
        [Parameter(Mandatory)][string]$FormatLabel,
        [Parameter(Mandatory)][object]$Scan,
        [Parameter(Mandatory)][int]$TemplateId,
        [Parameter(Mandatory)][string]$ReportId,
        [Parameter(Mandatory)][object]$ReportNode
    )

    $lines = New-Object System.Collections.Generic.List[string]
    $state = Get-XmlText -Node $ReportNode -XPath "STATUS/STATE"

    [void]$lines.Add(("Qualys could not generate the {0} report." -f $FormatLabel))
    [void]$lines.Add("")
    [void]$lines.Add(("Report ID: {0}" -f $ReportId))
    [void]$lines.Add(("Final state: {0}" -f $state))
    [void]$lines.Add(("Format: {0}" -f $FormatLabel))
    [void]$lines.Add(("Scan: '{0}'" -f $Scan.Title))
    [void]$lines.Add(("Scan reference: {0}" -f $Scan.Ref))
    [void]$lines.Add(("Template ID: {0}" -f $TemplateId))

    foreach ($pair in @(
            @("Report title", "TITLE"),
            @("Report type", "TYPE"),
            @("Output format", "OUTPUT_FORMAT"),
            @("Launched by", "USER_LOGIN"),
            @("Launched", "LAUNCH_DATETIME"),
            @("Size", "SIZE"),
            @("Expires", "EXPIRATION_DATETIME")
        )) {
        $value = Get-XmlText -Node $ReportNode -XPath $pair[1]

        if (-not (Test-BlankText -Text $value)) {
            [void]$lines.Add(("{0}: {1}" -f $pair[0], $value))
        }
    }

    [void]$lines.Add("")
    [void]$lines.Add("Status returned by Qualys:")

    $statusNode = $ReportNode.SelectSingleNode("STATUS")

    if ($null -ne $statusNode) {
        foreach ($child in $statusNode.ChildNodes) {
            if ($child.NodeType -eq [System.Xml.XmlNodeType]::Element) {
                [void]$lines.Add(("    {0}: {1}" -f $child.Name, $child.InnerText.Trim()))
            }
        }
    }
    else {
        [void]$lines.Add("    (no status element was returned)")
    }

    [void]$lines.Add("")
    [void]$lines.Add("Report entry exactly as Qualys returned it:")
    [void]$lines.Add((Get-QualysTextSnippet -Text $ReportNode.OuterXml -MaxLength 2000))
    [void]$lines.Add("")
    [void]$lines.Add(("To see the same status in Qualys, open Reports > Reports and look for report ID {0}." -f $ReportId))

    return ($lines -join "`r`n")
}

function Start-QualysReport {
    <#
        Launches one report (one output format per report) and returns its ID. The report is then generated by Qualys
        in the background, so several reports can be launched first and collected afterwards.
    #>
    param(
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$AuthHeader,
        [Parameter(Mandatory)][int]$TemplateId,
        [Parameter(Mandatory)][object]$Scan,
        [Parameter(Mandatory)][string]$FormatKey,
        [AllowNull()][scriptblock]$Pump,
        [AllowNull()][scriptblock]$Log
    )

    $label = Get-QualysFormatLabel -Key $FormatKey
    $reportTitle = "CompareQualysCSVs - {0} ({1})" -f $Scan.Title, $label

    if ($reportTitle.Length -gt 128) {
        $reportTitle = $reportTitle.Substring(0, 128)
    }

    $context = "Scan: '{0}'`r`nScan reference: {1}`r`nTemplate ID: {2}`r`nFormat: {3}`r`nMethod: report from a template" -f $Scan.Title, $Scan.Ref, $TemplateId, $label

    Send-QualysLog -Log $Log -Text ("Requesting a {0} report for scan '{1}' (template ID {2})." -f $label, $Scan.Title, $TemplateId)

    if ($null -ne $Pump) {
        [void](& $Pump ("Requesting the {0} report from Qualys..." -f $label))
    }

    try {
        $launch = Invoke-QualysRequest `
            -BaseUrl $BaseUrl `
            -AuthHeader $AuthHeader `
            -Path "/api/2.0/fo/report/" `
            -Method POST `
            -Parameters @{
                action        = "launch"
                template_id   = [string]$TemplateId
                output_format = $FormatKey
                report_refs   = [string]$Scan.Ref
                report_title  = $reportTitle
            } `
            -Pump $Pump `
            -Log $Log

        $launchXml = ConvertTo-QualysXmlDocument -Text $launch.Text -Context "report launch"
    }
    catch {
        if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
            throw
        }

        throw ("Qualys did not accept the request for the {0} report.`r`n{1}`r`nWhat went wrong: {2}" -f $label, $context, $_.Exception.Message)
    }

    $idNode = $launchXml.SelectSingleNode("//ITEM[KEY='ID']/VALUE")
    $reportId = ""

    if ($null -ne $idNode) {
        $reportId = $idNode.InnerText.Trim()
    }

    if ($reportId -notmatch '^\d+$') {
        throw ("Qualys accepted the request for the {0} report but no report ID was found in its answer.`r`n{1}`r`nFull response from Qualys:`r`n{2}" -f $label, $context, (Get-QualysTextSnippet -Text $launch.Text -MaxLength 1500))
    }

    Send-QualysLog -Log $Log -Text ("Qualys accepted the {0} request. Report ID {1}. It also appears in your Qualys Reports list." -f $label, $reportId)

    return [pscustomobject]@{
        FormatKey  = $FormatKey
        Label      = $label
        ReportId   = $reportId
        TemplateId = $TemplateId
        Context    = ($context + "`r`nReport ID: " + $reportId)
    }
}

function Wait-QualysReport {
    # Polls one launched report until Qualys finishes it. Throws, with the full Qualys status, if it fails or takes too long.
    param(
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$AuthHeader,
        [Parameter(Mandatory)][object]$Report,
        [Parameter(Mandatory)][object]$Scan,
        [Parameter(Mandatory)][string]$Role,
        [AllowNull()][scriptblock]$Pump,
        [AllowNull()][scriptblock]$Log
    )

    $waitStart = Get-Date
    $interval = 5
    $notFound = 0
    $lastLoggedState = ""
    $maxWaitMinutes = 90
    $reportId = $Report.ReportId
    $label = $Report.Label

    Send-QualysLog -Log $Log -Text ("Waiting for Qualys to generate the {0} report (ID {1}). Large scans can take several minutes." -f $label, $reportId)

    while ($true) {
        try {
            $listResponse = Invoke-QualysRequest `
                -BaseUrl $BaseUrl `
                -AuthHeader $AuthHeader `
                -Path "/api/2.0/fo/report/" `
                -Method GET `
                -Parameters @{ action = "list"; id = $reportId } `
                -RetryNetwork `
                -Pump $Pump `
                -Log $Log

            $listXml = ConvertTo-QualysXmlDocument -Text $listResponse.Text -Context "report list"
        }
        catch {
            if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
                throw
            }

            throw ("The status of the {0} report could not be checked.`r`n{1}`r`nWhat went wrong: {2}" -f $label, $Report.Context, $_.Exception.Message)
        }

        $reportNode = $null

        foreach ($node in $listXml.SelectNodes("//REPORT")) {
            if ((Get-XmlText -Node $node -XPath "ID") -eq $reportId) {
                $reportNode = $node
                break
            }
        }

        $stateText = "Waiting"
        $percentText = ""

        if ($null -eq $reportNode) {
            $notFound++

            if ($notFound -ge 3) {
                throw ("Report ID {0} was not found in the Qualys report list after it was launched.`r`n{1}`r`nFull response from Qualys:`r`n{2}" -f $reportId, $Report.Context, (Get-QualysTextSnippet -Text $listResponse.Text -MaxLength 1500))
            }
        }
        else {
            $stateText = Get-XmlText -Node $reportNode -XPath "STATUS/STATE"
            $percent = Get-XmlText -Node $reportNode -XPath "STATUS/PERCENT"
            $qualysMessage = Get-XmlText -Node $reportNode -XPath "STATUS/MESSAGE"

            if (-not (Test-BlankText -Text $percent)) {
                $percentText = " $percent%"
            }

            if ($stateText -ne $lastLoggedState) {
                $logLine = "{0} report {1} status: {2}{3}" -f $label, $reportId, $stateText, $percentText

                if (-not (Test-BlankText -Text $qualysMessage)) {
                    $logLine += " - " + $qualysMessage
                }

                Send-QualysLog -Log $Log -Text $logLine
                $lastLoggedState = $stateText
            }

            if ($stateText -eq "Finished") {
                break
            }

            if ($stateText -in @("Canceled", "Errors", "Error")) {
                throw (Get-QualysReportFailureText -Role $Role -FormatLabel $label -Scan $Scan -TemplateId ([int]$Report.TemplateId) -ReportId $reportId -ReportNode $reportNode)
            }
        }

        if (((Get-Date) - $waitStart).TotalMinutes -gt $maxWaitMinutes) {
            throw ("Qualys is still generating the {0} report after {1} minutes (last state: {2}).`r`n{3}`r`nThe report stays in your Qualys Reports list under ID {4}; download it from there or try again later." -f $label, $maxWaitMinutes, $stateText, $Report.Context, $reportId)
        }

        $statusText = "Waiting for the {0} report (ID {1}): {2}{3}" -f $label, $reportId, $stateText, $percentText

        if (-not (Test-BlankText -Text $listResponse.RateRemaining)) {
            $statusText += "; API calls left: " + $listResponse.RateRemaining
        }

        Wait-QualysSeconds -Seconds $interval -Message $statusText -Since $waitStart -Pump $Pump
        $interval = [Math]::Min(30, $interval + 5)
    }

    Send-QualysLog -Log $Log -Text ("{0} report {1} is ready after {2}." -f $label, $reportId, (Format-ElapsedText -Span ((Get-Date) - $waitStart)))
}

function Save-QualysReport {
    # Downloads a finished report, checks it, and saves it next to the other files.
    param(
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$AuthHeader,
        [Parameter(Mandatory)][object]$Report,
        [Parameter(Mandatory)][object]$Scan,
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$BaseName,
        [Parameter(Mandatory)][string]$Role,
        [bool]$Unzip = $false,
        [AllowNull()][scriptblock]$Pump,
        [AllowNull()][scriptblock]$Log
    )

    $overallStart = Get-Date
    $label = $Report.Label
    $tempPath = Get-QualysTempPath -Folder $Folder -BaseName $BaseName -FormatKey $Report.FormatKey
    $downloadedBytes = [long]0

    Send-QualysLog -Log $Log -Text ("Downloading the {0} report (ID {1})." -f $label, $Report.ReportId)

    try {
        try {
            $download = Invoke-QualysRequest `
                -BaseUrl $BaseUrl `
                -AuthHeader $AuthHeader `
                -Path "/api/2.0/fo/report/" `
                -Method GET `
                -Parameters @{ action = "fetch"; id = $Report.ReportId } `
                -OutFile $tempPath `
                -ResponseTimeoutSec 600 `
                -StallTimeoutSec 180 `
                -ProgressLabel ("Downloading the {0} report" -f $label) `
                -RetryNetwork `
                -Pump $Pump `
                -Log $Log

            $downloadedBytes = [long]$download.Bytes
        }
        catch {
            if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
                throw
            }

            throw ("Report ID {0} was generated, but it could not be downloaded.`r`n{1}`r`nWhat went wrong: {2}" -f $Report.ReportId, $Report.Context, $_.Exception.Message)
        }

        Send-QualysLog -Log $Log -Text ("Received {0} for the {1} report. Checking the file." -f (Format-ByteCount -Bytes $downloadedBytes), $label)

        $failurePrefix = "The {0} report was downloaded, but it is not a usable file.`r`n{1}" -f $label, $Report.Context

        return (Complete-QualysDownload `
            -TempPath $tempPath `
            -FormatKey $Report.FormatKey `
            -Folder $Folder `
            -BaseName $BaseName `
            -Scan $Scan `
            -FailurePrefix $failurePrefix `
            -Bytes $downloadedBytes `
            -StartedAt $overallStart `
            -Unzip $Unzip `
            -Pump $Pump `
            -Log $Log)
    }
    finally {
        if (Test-Path -LiteralPath $tempPath) {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
    }
}

# ------------------------------------------------------------
# Several formats for one scan
# ------------------------------------------------------------

function Export-QualysScanFiles {
    <#
        Downloads one scan in the requested formats and saves the files in the same folder with the same base name.
        1. Every report-based format (HTML, XML, PDF, and CSV when its source is a report) is launched first, so Qualys builds them at the same time.
        2. The CSV scan results download (if CSV uses it) runs while Qualys is building the reports.
        3. Each report is then waited for, downloaded, checked, and saved.
        One format failing does not stop the others; every format gets a result. Only a user stop throws.
    #>
    param(
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$AuthHeader,
        [Parameter(Mandatory)][object]$Scan,
        [Parameter(Mandatory)][string]$Folder,
        [Parameter(Mandatory)][string]$BaseName,
        [Parameter(Mandatory)][string[]]$FormatKeys,
        [Parameter(Mandatory)][ValidateSet("ScanResults", "Report")][string]$CsvSource,
        [AllowNull()][object]$TemplateId,
        [bool]$Unzip = $true,
        [Parameter(Mandatory)][string]$Role,
        [AllowNull()][scriptblock]$Pump,
        [AllowNull()][scriptblock]$Log
    )

    # Keep the standard order and ignore anything unknown.
    $ordered = New-Object System.Collections.Generic.List[string]

    foreach ($definition in $Script:QualysFormats) {
        if ($FormatKeys -contains $definition.Key) {
            [void]$ordered.Add($definition.Key)
        }
    }

    if ($ordered.Count -eq 0) {
        throw "No download format was selected."
    }

    $reportKeys = New-Object System.Collections.Generic.List[string]
    $directKeys = New-Object System.Collections.Generic.List[string]

    foreach ($key in $ordered) {
        if ($key -eq "csv" -and $CsvSource -eq "ScanResults") {
            [void]$directKeys.Add($key)
        }
        else {
            [void]$reportKeys.Add($key)
        }
    }

    if ($reportKeys.Count -gt 0 -and $null -eq $TemplateId) {
        throw ("A report template is needed for: {0}." -f ((@($reportKeys | ForEach-Object { Get-QualysFormatLabel -Key $_ })) -join ", "))
    }

    $results = New-Object System.Collections.Generic.List[object]
    $jobs = New-Object System.Collections.Generic.List[object]

    $addFailure = {
        param([string]$Key, [string]$Message)

        [void]$results.Add([pscustomobject]@{
            FormatKey = $Key
            Label     = (Get-QualysFormatLabel -Key $Key)
            Ok        = $false
            Path      = $null
            Bytes     = [long]0
            Error     = $Message
        })
    }

    $addSuccess = {
        param([string]$Key, [object]$Saved)

        [void]$results.Add([pscustomobject]@{
            FormatKey = $Key
            Label     = (Get-QualysFormatLabel -Key $Key)
            Ok        = $true
            Path      = $Saved.Path
            Bytes     = [long]$Saved.Bytes
            Error     = $null
        })
    }

    Send-QualysLog -Log $Log -Text ("Downloading {0} for scan '{1}': {2}." -f ($(if ($ordered.Count -eq 1) { "1 format" } else { "$($ordered.Count) formats" })), $Scan.Title, ((@($ordered | ForEach-Object { Get-QualysFormatLabel -Key $_ })) -join ", "))

    # 1. Launch the reports.
    foreach ($key in $reportKeys) {
        try {
            $job = Start-QualysReport -BaseUrl $BaseUrl -AuthHeader $AuthHeader -TemplateId ([int]$TemplateId) -Scan $Scan -FormatKey $key -Pump $Pump -Log $Log
            [void]$jobs.Add($job)
        }
        catch {
            if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
                throw
            }

            Send-QualysLog -Log $Log -Text ("{0} failed: {1}" -f (Get-QualysFormatLabel -Key $key), ($_.Exception.Message -replace "(\r?\n)+", " | "))
            & $addFailure $key $_.Exception.Message
        }
    }

    # 2. The CSV scan results download.
    foreach ($key in $directKeys) {
        try {
            $saved = Save-QualysScanResultsCsv -BaseUrl $BaseUrl -AuthHeader $AuthHeader -Scan $Scan -Folder $Folder -BaseName $BaseName -Role $Role -Pump $Pump -Log $Log
            & $addSuccess $key $saved
        }
        catch {
            if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
                throw
            }

            Send-QualysLog -Log $Log -Text ("CSV failed: {0}" -f ($_.Exception.Message -replace "(\r?\n)+", " | "))
            & $addFailure $key $_.Exception.Message
        }
    }

    # 3. Collect the reports.
    foreach ($job in $jobs) {
        try {
            Wait-QualysReport -BaseUrl $BaseUrl -AuthHeader $AuthHeader -Report $job -Scan $Scan -Role $Role -Pump $Pump -Log $Log
            $saved = Save-QualysReport -BaseUrl $BaseUrl -AuthHeader $AuthHeader -Report $job -Scan $Scan -Folder $Folder -BaseName $BaseName -Role $Role -Unzip $Unzip -Pump $Pump -Log $Log
            & $addSuccess $job.FormatKey $saved
        }
        catch {
            if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
                throw
            }

            Send-QualysLog -Log $Log -Text ("{0} failed: {1}" -f $job.Label, ($_.Exception.Message -replace "(\r?\n)+", " | "))
            & $addFailure $job.FormatKey $_.Exception.Message
        }
    }

    $orderIndex = @{}

    for ($i = 0; $i -lt $ordered.Count; $i++) {
        $orderIndex[$ordered[$i]] = $i
    }

    return @($results | Sort-Object -Property @{ Expression = { $orderIndex[$_.FormatKey] } })
}

function Get-QualysResultSummaryText {
    # Lists what was saved and, for anything that failed, the full details.
    param(
        [Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Results
    )

    $lines = New-Object System.Collections.Generic.List[string]
    $saved = @($Results | Where-Object { $_.Ok })
    $failed = @($Results | Where-Object { -not $_.Ok })

    if ($saved.Count -gt 0) {
        [void]$lines.Add(("Saved ({0}):" -f $saved.Count))

        foreach ($item in $saved) {
            [void]$lines.Add(("    {0}: {1} ({2})" -f $item.Label, $item.Path, (Format-ByteCount -Bytes $item.Bytes)))
        }
    }

    if ($failed.Count -gt 0) {
        if ($lines.Count -gt 0) {
            [void]$lines.Add("")
        }

        [void]$lines.Add(("Not downloaded ({0}):" -f $failed.Count))

        foreach ($item in $failed) {
            [void]$lines.Add("")
            [void]$lines.Add(("{0}:" -f $item.Label))
            [void]$lines.Add($item.Error)
        }
    }

    return ($lines -join "`r`n")
}

# ------------------------------------------------------------
# Qualys scan picker (opened by the From Qualys buttons)
# ------------------------------------------------------------

function Show-QualysDownloadDialog {
    param(
        [Parameter(Mandatory)][System.Windows.Forms.Form]$Owner,
        [Parameter(Mandatory)][ValidateSet("current", "prior")][string]$Role,
        [Parameter(Mandatory)][string]$BaseUrl,
        [Parameter(Mandatory)][string]$AuthHeader,
        [Parameter(Mandatory)][string]$Username,
        [Parameter(Mandatory)][string]$InitialFolder,
        [AllowNull()][string]$OtherPath
    )

    $settings = Read-QualysSettings

    $state = @{
        Scan         = $null
        Cancel       = $false
        Busy         = $false
        NameEdited   = $false
        SettingName  = $false
        CsvPath      = $null
        Files        = @()
        Downloaded   = $false
        Days         = 90
    }

    $green = [System.Drawing.Color]::FromArgb(0, 128, 0)
    $checkChar = [string][char]0x2713

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Download the $Role month scan from Qualys"
    $form.Font = New-Object System.Drawing.Font("Segoe UI", 9)
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Dpi
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterParent
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.ShowInTaskbar = $false
    $form.AutoSize = $true
    $form.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $form.Padding = New-Object System.Windows.Forms.Padding(14)

    # On a small or heavily scaled display, scroll instead of clipping.
    $workingArea = [System.Windows.Forms.Screen]::FromControl($Owner).WorkingArea
    $form.MaximumSize = New-Object System.Drawing.Size($workingArea.Width, $workingArea.Height)
    $form.AutoScroll = $true

    $rowCount = 16
    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.ColumnCount = 3
    $layout.RowCount = $rowCount
    $layout.AutoSize = $true
    $layout.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    [void]$layout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::AutoSize)))
    [void]$layout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute, 540)))
    [void]$layout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::AutoSize)))

    for ($rowIndex = 0; $rowIndex -lt $rowCount; $rowIndex++) {
        [void]$layout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize)))
    }

    $cellMargin = New-Object System.Windows.Forms.Padding(3, 5, 3, 5)
    $buttonMargin = New-Object System.Windows.Forms.Padding(3, 3, 3, 3)
    $left = [System.Windows.Forms.AnchorStyles]::Left

    # Row 0 - heading
    $heading = New-Object System.Windows.Forms.Label
    $heading.Text = "Select the scan to use as the $Role month, choose the formats, and choose where to save the files."
    $heading.AutoSize = $true
    $heading.Margin = New-Object System.Windows.Forms.Padding(3, 3, 3, 8)
    $layout.Controls.Add($heading, 0, 0)
    $layout.SetColumnSpan($heading, 3)

    # Row 1 - find scans
    $findLabel = New-Object System.Windows.Forms.Label
    $findLabel.Text = "Find scans:"
    $findLabel.AutoSize = $true
    $findLabel.Anchor = $left
    $findLabel.Margin = $cellMargin

    $findPanel = New-Object System.Windows.Forms.FlowLayoutPanel
    $findPanel.FlowDirection = [System.Windows.Forms.FlowDirection]::LeftToRight
    $findPanel.WrapContents = $false
    $findPanel.AutoSize = $true
    $findPanel.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $findPanel.Margin = New-Object System.Windows.Forms.Padding(0)

    $daysLabel = New-Object System.Windows.Forms.Label
    $daysLabel.Text = "Last"
    $daysLabel.AutoSize = $true
    $daysLabel.Margin = New-Object System.Windows.Forms.Padding(3, 7, 3, 3)

    $daysBox = New-Object System.Windows.Forms.NumericUpDown
    $daysBox.Minimum = 1
    $daysBox.Maximum = 730
    $daysBox.Value = [decimal]$settings.DaysBack
    $daysBox.Width = 60

    $daysLabel2 = New-Object System.Windows.Forms.Label
    $daysLabel2.Text = "days;  title contains:"
    $daysLabel2.AutoSize = $true
    $daysLabel2.Margin = New-Object System.Windows.Forms.Padding(3, 7, 3, 3)

    $filterBox = New-Object System.Windows.Forms.TextBox
    $filterBox.Width = 220

    [void]$findPanel.Controls.Add($daysLabel)
    [void]$findPanel.Controls.Add($daysBox)
    [void]$findPanel.Controls.Add($daysLabel2)
    [void]$findPanel.Controls.Add($filterBox)

    $refreshButton = New-Object System.Windows.Forms.Button
    $refreshButton.Text = "Refresh"
    $refreshButton.AutoSize = $true
    $refreshButton.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $refreshButton.Anchor = $left
    $refreshButton.Margin = $buttonMargin

    $layout.Controls.Add($findLabel, 0, 1)
    $layout.Controls.Add($findPanel, 1, 1)
    $layout.Controls.Add($refreshButton, 2, 1)

    # Row 2 - scan list
    $list = New-Object System.Windows.Forms.ListView
    $list.View = [System.Windows.Forms.View]::Details
    $list.FullRowSelect = $true
    $list.MultiSelect = $false
    $list.HideSelection = $false
    $list.Size = New-Object System.Drawing.Size(720, 170)
    $list.Dock = [System.Windows.Forms.DockStyle]::Fill
    $list.Margin = New-Object System.Windows.Forms.Padding(3, 6, 3, 3)

    # The Launched column follows the "UTC dates" choice in the main window.
    $launchedHeader = "Launched (local)"

    if ($Script:UseUtcDates) {
        $launchedHeader = "Launched (UTC)"
    }

    $columnDefinitions = @(
        @{ Text = "Title";         Percent = 30 },
        @{ Text = $launchedHeader; Percent = 17 },
        @{ Text = "Type";          Percent = 9 },
        @{ Text = "Processed";     Percent = 10 },
        @{ Text = "Target";        Percent = 16 },
        @{ Text = "Reference";     Percent = 18 }
    )

    foreach ($definition in $columnDefinitions) {
        [void]$list.Columns.Add($definition.Text, 100)
    }

    $layout.Controls.Add($list, 0, 2)
    $layout.SetColumnSpan($list, 3)

    # Row 3 - selected scan (green check)
    $selectedPanel = New-Object System.Windows.Forms.FlowLayoutPanel
    $selectedPanel.FlowDirection = [System.Windows.Forms.FlowDirection]::LeftToRight
    $selectedPanel.WrapContents = $false
    $selectedPanel.AutoSize = $true
    $selectedPanel.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $selectedPanel.Margin = New-Object System.Windows.Forms.Padding(3, 2, 3, 2)
    $selectedPanel.Visible = $false

    $selectedMark = New-Object System.Windows.Forms.Label
    $selectedMark.AutoSize = $true
    $selectedMark.Font = New-Object System.Drawing.Font("Segoe UI Symbol", 10, [System.Drawing.FontStyle]::Bold)
    $selectedMark.ForeColor = $green
    $selectedMark.Margin = New-Object System.Windows.Forms.Padding(0, 0, 4, 0)

    $selectedText = New-Object System.Windows.Forms.Label
    $selectedText.AutoSize = $true
    $selectedText.MaximumSize = New-Object System.Drawing.Size(660, 0)
    $selectedText.ForeColor = $green
    $selectedText.Margin = New-Object System.Windows.Forms.Padding(0, 2, 0, 0)

    [void]$selectedPanel.Controls.Add($selectedMark)
    [void]$selectedPanel.Controls.Add($selectedText)
    $layout.Controls.Add($selectedPanel, 0, 3)
    $layout.SetColumnSpan($selectedPanel, 3)

    # Row 4 - formats
    $formatLabel = New-Object System.Windows.Forms.Label
    $formatLabel.Text = "Download as:"
    $formatLabel.AutoSize = $true
    $formatLabel.Anchor = $left
    $formatLabel.Margin = $cellMargin

    $formatPanel = New-Object System.Windows.Forms.FlowLayoutPanel
    $formatPanel.FlowDirection = [System.Windows.Forms.FlowDirection]::LeftToRight
    $formatPanel.WrapContents = $false
    $formatPanel.AutoSize = $true
    $formatPanel.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $formatPanel.Margin = New-Object System.Windows.Forms.Padding(0)

    $formatChecks = @{}

    foreach ($definition in $Script:QualysFormats) {
        $check = New-Object System.Windows.Forms.CheckBox
        $check.Text = $definition.Label
        $check.AutoSize = $true
        $check.Checked = ($Script:QualysDefaultFormats -contains $definition.Key)
        $check.Margin = New-Object System.Windows.Forms.Padding(3, 3, 18, 3)
        $formatChecks[$definition.Key] = $check
        [void]$formatPanel.Controls.Add($check)
    }

    $layout.Controls.Add($formatLabel, 0, 4)
    $layout.Controls.Add($formatPanel, 1, 4)
    $layout.SetColumnSpan($formatPanel, 2)

    # Row 5 - unzip HTML
    $unzipCheck = New-Object System.Windows.Forms.CheckBox
    $unzipCheck.Text = "Unzip the HTML report into a folder (the ZIP is then removed)"
    $unzipCheck.AutoSize = $true
    $unzipCheck.Checked = $true
    $unzipCheck.Margin = New-Object System.Windows.Forms.Padding(3, 0, 3, 3)
    $layout.Controls.Add($unzipCheck, 1, 5)
    $layout.SetColumnSpan($unzipCheck, 2)

    # Row 6 - where the CSV comes from
    $csvSourceLabel = New-Object System.Windows.Forms.Label
    $csvSourceLabel.Text = "CSV comes from:"
    $csvSourceLabel.AutoSize = $true
    $csvSourceLabel.Anchor = $left
    $csvSourceLabel.Margin = $cellMargin

    $csvSourceBox = New-Object System.Windows.Forms.ComboBox
    $csvSourceBox.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
    $csvSourceBox.Dock = [System.Windows.Forms.DockStyle]::Fill
    $csvSourceBox.Margin = $cellMargin

    foreach ($sourceChoice in $Script:QualysCsvSourceChoices) {
        [void]$csvSourceBox.Items.Add($sourceChoice)
    }

    if ($settings.CsvSource -eq "Report") {
        $csvSourceBox.SelectedIndex = 1
    }
    else {
        $csvSourceBox.SelectedIndex = 0
    }

    $layout.Controls.Add($csvSourceLabel, 0, 6)
    $layout.Controls.Add($csvSourceBox, 1, 6)

    # Row 7 - report template (HTML, XML, PDF, and CSV from a report)
    $templateLabel = New-Object System.Windows.Forms.Label
    $templateLabel.Text = "Report template:"
    $templateLabel.AutoSize = $true
    $templateLabel.Anchor = $left
    $templateLabel.Margin = $cellMargin

    $templateBox = New-Object System.Windows.Forms.ComboBox
    $templateBox.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDown
    $templateBox.Dock = [System.Windows.Forms.DockStyle]::Fill
    $templateBox.Margin = $cellMargin
    $templateBox.Text = $settings.TemplateText

    $templateHint = New-Object System.Windows.Forms.Label
    $templateHint.Text = "Needed for HTML, XML, PDF"
    $templateHint.AutoSize = $true
    $templateHint.ForeColor = [System.Drawing.SystemColors]::GrayText
    $templateHint.Anchor = $left
    $templateHint.Margin = $buttonMargin

    $layout.Controls.Add($templateLabel, 0, 7)
    $layout.Controls.Add($templateBox, 1, 7)
    $layout.Controls.Add($templateHint, 2, 7)

    # Row 8 - save folder
    $folderLabel = New-Object System.Windows.Forms.Label
    $folderLabel.Text = "Save in folder:"
    $folderLabel.AutoSize = $true
    $folderLabel.Anchor = $left
    $folderLabel.Margin = $cellMargin

    $folderBox = New-Object System.Windows.Forms.TextBox
    $folderBox.Dock = [System.Windows.Forms.DockStyle]::Fill
    $folderBox.Margin = $cellMargin
    $folderBox.Text = $InitialFolder

    $folderBrowse = New-Object System.Windows.Forms.Button
    $folderBrowse.Text = "Browse..."
    $folderBrowse.AutoSize = $true
    $folderBrowse.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $folderBrowse.Anchor = $left
    $folderBrowse.Margin = $buttonMargin

    $layout.Controls.Add($folderLabel, 0, 8)
    $layout.Controls.Add($folderBox, 1, 8)
    $layout.Controls.Add($folderBrowse, 2, 8)

    # Row 9 - file name
    $nameLabel = New-Object System.Windows.Forms.Label
    $nameLabel.Text = "File name:"
    $nameLabel.AutoSize = $true
    $nameLabel.Anchor = $left
    $nameLabel.Margin = $cellMargin

    $nameBox = New-Object System.Windows.Forms.TextBox
    $nameBox.Dock = [System.Windows.Forms.DockStyle]::Fill
    $nameBox.Margin = $cellMargin

    $nameReset = New-Object System.Windows.Forms.Button
    $nameReset.Text = "Use scan title"
    $nameReset.AutoSize = $true
    $nameReset.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $nameReset.Anchor = $left
    $nameReset.Margin = $buttonMargin

    $layout.Controls.Add($nameLabel, 0, 9)
    $layout.Controls.Add($nameBox, 1, 9)
    $layout.Controls.Add($nameReset, 2, 9)

    # Row 10 - preview of the files that will be created
    $previewLabel = New-Object System.Windows.Forms.Label
    $previewLabel.Text = "Select a scan to see the file names."
    $previewLabel.AutoSize = $true
    $previewLabel.MaximumSize = New-Object System.Drawing.Size(600, 0)
    $previewLabel.ForeColor = [System.Drawing.SystemColors]::GrayText
    $previewLabel.Margin = New-Object System.Windows.Forms.Padding(3, 0, 3, 4)
    $layout.Controls.Add($previewLabel, 1, 10)
    $layout.SetColumnSpan($previewLabel, 2)

    # Row 11 - files that already exist in the folder (green check)
    $existsPanel = New-Object System.Windows.Forms.FlowLayoutPanel
    $existsPanel.FlowDirection = [System.Windows.Forms.FlowDirection]::LeftToRight
    $existsPanel.WrapContents = $false
    $existsPanel.AutoSize = $true
    $existsPanel.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $existsPanel.Margin = New-Object System.Windows.Forms.Padding(3, 0, 3, 4)
    $existsPanel.Visible = $false

    $existsMark = New-Object System.Windows.Forms.Label
    $existsMark.AutoSize = $true
    $existsMark.Text = $checkChar
    $existsMark.Font = New-Object System.Drawing.Font("Segoe UI Symbol", 10, [System.Drawing.FontStyle]::Bold)
    $existsMark.ForeColor = $green
    $existsMark.Margin = New-Object System.Windows.Forms.Padding(0, 0, 4, 0)

    $existsText = New-Object System.Windows.Forms.Label
    $existsText.AutoSize = $true
    $existsText.MaximumSize = New-Object System.Drawing.Size(560, 0)
    $existsText.ForeColor = $green
    $existsText.Margin = New-Object System.Windows.Forms.Padding(0, 2, 0, 0)

    [void]$existsPanel.Controls.Add($existsMark)
    [void]$existsPanel.Controls.Add($existsText)
    $layout.Controls.Add($existsPanel, 1, 11)
    $layout.SetColumnSpan($existsPanel, 2)

    # Row 12 - live status, Row 13 - progress
    $statusLabel = New-Object System.Windows.Forms.Label
    $statusLabel.Text = "Ready."
    $statusLabel.AutoSize = $true
    $statusLabel.MaximumSize = New-Object System.Drawing.Size(720, 0)
    $statusLabel.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
    $statusLabel.Margin = New-Object System.Windows.Forms.Padding(3, 8, 3, 3)
    $layout.Controls.Add($statusLabel, 0, 12)
    $layout.SetColumnSpan($statusLabel, 3)

    $progress = New-Object System.Windows.Forms.ProgressBar
    $progress.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
    $progress.Dock = [System.Windows.Forms.DockStyle]::Fill
    $progress.Height = 14
    $progress.Margin = New-Object System.Windows.Forms.Padding(3, 3, 3, 3)
    $layout.Controls.Add($progress, 0, 13)
    $layout.SetColumnSpan($progress, 3)

    # Row 14 - log
    $logBox = New-Object System.Windows.Forms.TextBox
    $logBox.Multiline = $true
    $logBox.ReadOnly = $true
    $logBox.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
    $logBox.Size = New-Object System.Drawing.Size(720, 110)
    $logBox.Dock = [System.Windows.Forms.DockStyle]::Fill
    $logBox.Margin = New-Object System.Windows.Forms.Padding(3, 3, 3, 3)
    $layout.Controls.Add($logBox, 0, 14)
    $layout.SetColumnSpan($logBox, 3)

    # Row 15 - buttons
    $buttonPanel = New-Object System.Windows.Forms.FlowLayoutPanel
    $buttonPanel.FlowDirection = [System.Windows.Forms.FlowDirection]::RightToLeft
    $buttonPanel.WrapContents = $false
    $buttonPanel.AutoSize = $true
    $buttonPanel.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $buttonPanel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $buttonPanel.Margin = New-Object System.Windows.Forms.Padding(3, 8, 3, 3)

    $closeButton = New-Object System.Windows.Forms.Button
    $closeButton.Text = "Close"
    $closeButton.AutoSize = $true
    $closeButton.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $closeButton.Padding = New-Object System.Windows.Forms.Padding(10, 2, 10, 2)

    $downloadButton = New-Object System.Windows.Forms.Button
    $downloadButton.Text = "Download"
    $downloadButton.AutoSize = $true
    $downloadButton.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $downloadButton.Padding = New-Object System.Windows.Forms.Padding(10, 2, 10, 2)
    $downloadButton.Enabled = $false

    $buttonPanel.Controls.Add($closeButton)
    $buttonPanel.Controls.Add($downloadButton)

    $layout.Controls.Add($buttonPanel, 0, 15)
    $layout.SetColumnSpan($buttonPanel, 3)

    $form.Controls.Add($layout)

    # ---- helpers shared by the event handlers ----

    # Called by the Qualys functions while they work. A message updates the status line; the return value is the Stop request.
    $pump = {
        param($Message)

        if (-not (Test-BlankText -Text $Message)) {
            $statusLabel.Text = $Message
        }

        [System.Windows.Forms.Application]::DoEvents()
        return [bool]$state.Cancel
    }

    $log = {
        param([string]$Text)

        $stamp = (Get-Date).ToString("HH:mm:ss")
        $logBox.AppendText(("[{0}] {1}`r`n" -f $stamp, $Text))
        $logBox.SelectionStart = $logBox.TextLength
        $logBox.ScrollToCaret()
        Write-Host ("[{0}] Qualys: {1}" -f $stamp, $Text) -ForegroundColor Gray
        [System.Windows.Forms.Application]::DoEvents()
    }

    $getSelectedFormats = {
        $keys = New-Object System.Collections.Generic.List[string]

        foreach ($definition in $Script:QualysFormats) {
            if ($formatChecks[$definition.Key].Checked) {
                [void]$keys.Add($definition.Key)
            }
        }

        return ,$keys.ToArray()
    }

    # A report template is needed for everything except a CSV that comes from the scan results download.
    $needsTemplate = {
        $formats = & $getSelectedFormats

        foreach ($key in $formats) {
            if ($key -ne "csv") {
                return $true
            }
        }

        if ($formats -contains "csv" -and $csvSourceBox.SelectedIndex -eq 1) {
            return $true
        }

        return $false
    }

    $updateButtons = {
        $formats = & $getSelectedFormats
        $downloadButton.Enabled = (-not $state.Busy) -and ($null -ne $state.Scan) -and ($formats.Count -gt 0)
    }

    # Enables only the controls that apply to the current choices.
    $applyFormatState = {
        $formats = & $getSelectedFormats
        $hasHtml = ($formats -contains "html")
        $hasCsv = ($formats -contains "csv")
        $templateNeeded = & $needsTemplate

        $unzipCheck.Enabled = $hasHtml -and (-not $state.Busy)
        $csvSourceBox.Enabled = $hasCsv -and (-not $state.Busy)
        $csvSourceLabel.Enabled = $hasCsv
        $templateBox.Enabled = $templateNeeded -and (-not $state.Busy)
        $templateLabel.Enabled = $templateNeeded
        $templateHint.Enabled = $templateNeeded

        & $updateButtons
    }

    # Shows the files that will be created and, in green, any of them that already exist in the folder.
    $updatePreview = {
        $existsPanel.Visible = $false

        $baseName = Get-QualysBaseNameFromText -Text $nameBox.Text
        $formats = & $getSelectedFormats

        if ($formats.Count -eq 0) {
            $previewLabel.Text = "Select at least one format."
            return
        }

        if (Test-BlankText -Text $baseName) {
            $previewLabel.Text = "Enter a file name, or select a scan to fill in the default."
            return
        }

        $folderText = Get-CleanPathText -Text $folderBox.Text
        $names = New-Object System.Collections.Generic.List[string]
        $existingNames = New-Object System.Collections.Generic.List[string]

        foreach ($definition in $Script:QualysFormats) {
            if ($formats -notcontains $definition.Key) {
                continue
            }

            $displayName = ""
            $targetPath = ""

            try {
                switch ($definition.Key) {
                    "csv" {
                        $displayName = $baseName + ".csv"
                        $targetPath = Get-QualysTargetPath -Folder $folderText -BaseName $baseName -FormatKey "csv"
                    }
                    "xml" {
                        $displayName = $baseName + ".xml"
                        $targetPath = Get-QualysTargetPath -Folder $folderText -BaseName $baseName -FormatKey "xml"
                    }
                    "pdf" {
                        $displayName = $baseName + ".pdf"
                        $targetPath = Get-QualysTargetPath -Folder $folderText -BaseName $baseName -FormatKey "pdf"
                    }
                    "html" {
                        if ($unzipCheck.Checked) {
                            $displayName = $baseName + "_html (folder)"
                            $targetPath = Get-QualysHtmlFolderPath -Folder $folderText -BaseName $baseName
                        }
                        else {
                            $displayName = $baseName + "_html.zip"
                            $targetPath = Get-QualysTargetPath -Folder $folderText -BaseName $baseName -FormatKey "html"
                        }
                    }
                }
            }
            catch {
                $targetPath = ""
            }

            [void]$names.Add($displayName)

            if (-not (Test-BlankText -Text $folderText) -and -not (Test-BlankText -Text $targetPath)) {
                try {
                    if (Test-Path -LiteralPath $targetPath) {
                        [void]$existingNames.Add($displayName)
                    }
                }
                catch {
                    # Ignore a path that cannot be tested.
                }
            }
        }

        $previewLabel.Text = "Will save: " + ($names -join ",  ")

        if ($existingNames.Count -gt 0) {
            $existsText.Text = "Already in the folder (they will be replaced): " + ($existingNames -join ",  ")
            $existsPanel.Visible = $true
        }
    }

    $setBusy = {
        param([bool]$Busy)

        $state.Busy = $Busy
        $enabled = -not $Busy

        $busyControls = New-Object System.Collections.Generic.List[object]

        foreach ($control in @($daysBox, $filterBox, $refreshButton, $list, $unzipCheck, $csvSourceBox, $templateBox, $folderBox, $folderBrowse, $nameBox, $nameReset)) {
            [void]$busyControls.Add($control)
        }

        foreach ($definition in $Script:QualysFormats) {
            [void]$busyControls.Add($formatChecks[$definition.Key])
        }

        foreach ($control in $busyControls) {
            $control.Enabled = $enabled
        }

        if ($Busy) {
            $closeButton.Text = "Stop"
            $progress.Style = [System.Windows.Forms.ProgressBarStyle]::Marquee
            $progress.MarqueeAnimationSpeed = 30
        }
        else {
            $closeButton.Text = "Close"
            $progress.MarqueeAnimationSpeed = 0
            $progress.Style = [System.Windows.Forms.ProgressBarStyle]::Continuous
            $progress.Value = 0
            & $applyFormatState
        }

        & $updateButtons
        [System.Windows.Forms.Application]::DoEvents()
    }

    $sizeColumns = {
        $usable = $list.ClientSize.Width - 4

        if ($usable -gt 100) {
            for ($i = 0; $i -lt $columnDefinitions.Count; $i++) {
                $list.Columns[$i].Width = [int][Math]::Floor($usable * $columnDefinitions[$i].Percent / 100)
            }
        }
    }

    $showMessage = {
        param([string]$Text, [string]$Caption)

        [void][System.Windows.Forms.MessageBox]::Show($form, $Text, $Caption, [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
    }

    # Green check and text for the selected scan.
    $updateSelected = {
        if ($null -eq $state.Scan) {
            $selectedPanel.Visible = $false
            return
        }

        $when = "launch date/time unknown"

        if ($null -ne $state.Scan.Launch) {
            $when = "launched " + (Format-QualysTimeText -Time $state.Scan.Launch)
        }

        $selectedMark.Text = $checkChar
        $selectedText.Text = "Selected: {0} - {1} - {2}" -f $state.Scan.Title, $when, $state.Scan.Ref
        $selectedPanel.Visible = $true
    }

    $setSuggestedName = {
        if ($null -eq $state.Scan) {
            return
        }

        $state.SettingName = $true
        $nameBox.Text = Get-QualysSuggestedBaseName -Scan $state.Scan
        $state.SettingName = $false
        $state.NameEdited = $false
        & $updatePreview
    }

    $populate = {
        $filterText = $filterBox.Text.Trim()
        $selectedRef = $null

        if ($null -ne $state.Scan) {
            $selectedRef = $state.Scan.Ref
        }

        $scans = @()

        if ($null -ne $Script:QualysScanCache) {
            $scans = @($Script:QualysScanCache.Scans)
        }

        $list.BeginUpdate()

        try {
            $list.Items.Clear()

            foreach ($scan in $scans) {
                if ($filterText.Length -gt 0 -and $scan.Title.IndexOf($filterText, [System.StringComparison]::OrdinalIgnoreCase) -lt 0) {
                    continue
                }

                $when = ""

                if ($null -ne $scan.Launch) {
                    $when = Get-QualysDateText -Time $scan.Launch -Format "yyyy-MM-dd HH:mm"
                }

                $item = New-Object System.Windows.Forms.ListViewItem($scan.Title)
                [void]$item.SubItems.Add($when)
                [void]$item.SubItems.Add($scan.Type)
                [void]$item.SubItems.Add($scan.Processed)
                [void]$item.SubItems.Add($scan.Target)
                [void]$item.SubItems.Add($scan.Ref)
                $item.Tag = $scan
                [void]$list.Items.Add($item)

                if ($null -ne $selectedRef -and $scan.Ref -eq $selectedRef) {
                    $item.Selected = $true
                }
            }
        }
        finally {
            $list.EndUpdate()
        }

        & $sizeColumns
    }

    # Loads the scan report templates. Results are cached. The caller manages the busy state.
    $fillTemplates = {
        $templateKey = "{0}|{1}" -f $BaseUrl.ToLowerInvariant(), $Username.Trim().ToLowerInvariant()
        $haveTemplates = ($null -ne $Script:QualysTemplateCache) -and ($Script:QualysTemplateCache.Key -eq $templateKey)

        if (-not $haveTemplates) {
            $statusLabel.Text = "Listing scan report templates..."
            $templates = @()

            try {
                $templates = @(Get-QualysScanTemplateChoices -BaseUrl $BaseUrl -AuthHeader $AuthHeader -Pump $pump -Log $log)
                & $log ("Found {0} scan report template(s)." -f $templates.Count)
            }
            catch {
                if ($_.Exception.Message -eq $Script:QualysCancelMessage) { throw }
                & $log ("The template list could not be loaded ({0}). Type the template ID in the Report template box." -f $_.Exception.Message)
            }

            $Script:QualysTemplateCache = [pscustomobject]@{ Key = $templateKey; Items = $templates }
        }

        # Fill the template list and re-select the remembered template.
        $savedText = $templateBox.Text
        $templateBox.Items.Clear()

        foreach ($templateChoice in @($Script:QualysTemplateCache.Items)) {
            [void]$templateBox.Items.Add($templateChoice)
        }

        $savedId = Get-QualysTemplateIdFromText -Text $savedText

        if ($null -ne $savedId) {
            foreach ($templateChoice in @($Script:QualysTemplateCache.Items)) {
                if ((Get-QualysTemplateIdFromText -Text $templateChoice) -eq $savedId) {
                    $templateBox.Text = $templateChoice
                    break
                }
            }
        }
    }

    # Loads the scan list (and the templates when they are needed). Results are cached.
    $loadScans = {
        param([bool]$Force)

        $days = [int]$daysBox.Value
        $scanKey = "{0}|{1}|{2}" -f $BaseUrl.ToLowerInvariant(), $Username.Trim().ToLowerInvariant(), $days
        $haveScans = (-not $Force) -and ($null -ne $Script:QualysScanCache) -and ($Script:QualysScanCache.Key -eq $scanKey)
        $templatesNeeded = & $needsTemplate

        if ($haveScans -and -not $templatesNeeded) {
            & $populate
            $statusLabel.Text = ("Showing {0} finished scan(s) from the last {1} days. Click Refresh to reload." -f @($Script:QualysScanCache.Scans).Count, $days)
            return
        }

        $busyStarted = $false

        try {
            $state.Cancel = $false
            & $setBusy $true
            $busyStarted = $true

            if (-not $haveScans) {
                $statusLabel.Text = "Connecting to Qualys and listing finished scans from the last $days days..."
                & $log ("Listing finished scans from the last {0} days." -f $days)
                $scans = @(Get-QualysScanList -BaseUrl $BaseUrl -AuthHeader $AuthHeader -DaysBack $days -Pump $pump -Log $log)
                $Script:QualysScanCache = [pscustomobject]@{ Key = $scanKey; Scans = $scans }
                & $log ("Found {0} finished scan(s)." -f $scans.Count)
            }

            if ($templatesNeeded) {
                & $fillTemplates
            }

            & $populate
            $statusLabel.Text = ("Found {0} finished scan(s) from the last {1} days. Select one, then click Download." -f @($Script:QualysScanCache.Scans).Count, $days)
        }
        catch {
            if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
                $statusLabel.Text = "Stopped."
            }
            else {
                $statusLabel.Text = "Could not list the scans. Check the sign-in details, then click Refresh."
                & $log ("Error: {0}" -f $_.Exception.Message)
                & $showMessage $_.Exception.Message "Qualys"
            }
        }
        finally {
            if ($busyStarted) { & $setBusy $false }
        }
    }

    # Loads the templates when a format that needs them is turned on after the list was already shown.
    $onFormatsChanged = {
        & $applyFormatState
        & $updatePreview

        if ($state.Busy) {
            return
        }

        $templateKey = "{0}|{1}" -f $BaseUrl.ToLowerInvariant(), $Username.Trim().ToLowerInvariant()
        $haveTemplates = ($null -ne $Script:QualysTemplateCache) -and ($Script:QualysTemplateCache.Key -eq $templateKey)

        if ((& $needsTemplate) -and -not $haveTemplates) {
            $busyStarted = $false

            try {
                $state.Cancel = $false
                & $setBusy $true
                $busyStarted = $true
                & $fillTemplates
                $statusLabel.Text = "Choose a report template, select a scan, then click Download."
            }
            catch {
                if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
                    $statusLabel.Text = "Stopped."
                }
                else {
                    $statusLabel.Text = "The template list could not be loaded."
                    & $log ("Error: {0}" -f $_.Exception.Message)
                    & $showMessage $_.Exception.Message "Qualys"
                }
            }
            finally {
                if ($busyStarted) { & $setBusy $false }
            }
        }
    }

    # ---- initial state ----
    & $applyFormatState
    & $updatePreview

    # ---- events ----
    $form.Add_Shown({
        & $sizeColumns
        & $loadScans $false
    })

    $refreshButton.Add_Click({
        & $loadScans $true
    })

    $filterBox.Add_TextChanged({
        & $populate
    })

    foreach ($definition in $Script:QualysFormats) {
        $formatChecks[$definition.Key].Add_CheckedChanged({
            & $onFormatsChanged
        })
    }

    $unzipCheck.Add_CheckedChanged({
        & $updatePreview
    })

    $csvSourceBox.Add_SelectedIndexChanged({
        & $onFormatsChanged
    })

    $list.Add_SelectedIndexChanged({
        if ($list.SelectedItems.Count -eq 1) {
            $state.Scan = $list.SelectedItems[0].Tag

            if (-not $state.NameEdited) {
                & $setSuggestedName
            }
        }

        & $updateSelected
        & $updateButtons
    })

    $nameBox.Add_TextChanged({
        if (-not $state.SettingName) {
            $state.NameEdited = $true
        }

        & $updatePreview
    })

    $folderBox.Add_TextChanged({
        & $updatePreview
    })

    $nameReset.Add_Click({
        & $setSuggestedName
    })

    $folderBrowse.Add_Click({
        try {
            $dialog = New-Object System.Windows.Forms.FolderBrowserDialog

            try {
                $dialog.Description = "Choose the folder for the downloaded files"
                $dialog.SelectedPath = Get-ExistingFolderFromPathText -Text $folderBox.Text -Fallback $InitialFolder

                if ($dialog.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {
                    $folderBox.Text = $dialog.SelectedPath
                }
            }
            finally {
                $dialog.Dispose()
            }
        }
        catch {
            & $showMessage $_.Exception.Message "Browse failed"
        }
    })

    $downloadButton.Add_Click({
        $busyStarted = $false

        try {
            if ($null -eq $state.Scan) {
                & $showMessage "Select a scan in the list first." "Choose a scan"
                return
            }

            $formats = & $getSelectedFormats

            if ($formats.Count -eq 0) {
                & $showMessage "Select at least one format to download." "Choose a format"
                return
            }

            $templateId = $null

            if (& $needsTemplate) {
                $templateId = Get-QualysTemplateIdFromText -Text $templateBox.Text

                if ($null -eq $templateId) {
                    & $showMessage "HTML, XML, and PDF reports need a report template. Choose one, or type its ID (for example: 1234567, or My Template (ID 1234567))." "Report template"
                    [void]$templateBox.Focus()
                    return
                }
            }

            $folder = Get-CleanPathText -Text $folderBox.Text

            if (Test-BlankText -Text $folder) {
                & $showMessage "Choose the folder to save the files in." "Save folder"
                [void]$folderBox.Focus()
                return
            }

            $baseName = Get-QualysBaseNameFromText -Text $nameBox.Text

            if (Test-BlankText -Text $baseName) {
                & $showMessage "Enter a file name." "File name"
                [void]$nameBox.Focus()
                return
            }

            if ($baseName.IndexOfAny([System.IO.Path]::GetInvalidFileNameChars()) -ge 0) {
                & $showMessage "The file name cannot contain any of these characters:  \ / : * ? `" < > |" "File name"
                [void]$nameBox.Focus()
                return
            }

            if (Test-QualysReservedFileName -Name $baseName) {
                & $showMessage "Windows does not allow '$baseName' as a file name (CON, PRN, AUX, NUL, COM1-9 and LPT1-9 are reserved). Use a different name." "File name"
                [void]$nameBox.Focus()
                return
            }

            try {
                $testPath = [System.IO.Path]::GetFullPath((Join-Path -Path $folder -ChildPath ($baseName + ".csv")))
            }
            catch {
                & $showMessage "The folder or file name is not valid, or it is too long:`r`n`r`n$folder`r`n$baseName" "Save location"
                return
            }

            # The longest name used while downloading is the temporary file, 10 characters longer than the .csv name.
            # Windows programs, including this one and Excel, stop working with paths of 260 characters or more.
            if (($testPath.Length + 10) -gt 259) {
                & $showMessage ("The path of the downloaded files would be about {0} characters long, and Windows allows at most 259.`r`n`r`nChoose a folder closer to the top of the drive, or a shorter file name.`r`n`r`n{1}" -f ($testPath.Length + 10), $testPath) "Path too long"
                [void]$folderBox.Focus()
                return
            }

            $unzip = [bool]$unzipCheck.Checked
            $otherClean = Get-CleanPathText -Text $OtherPath
            $otherRole = "prior"

            if ($Role -eq "prior") {
                $otherRole = "current"
            }

            # The CSV must not replace the file already chosen for the other month.
            if (($formats -contains "csv") -and -not (Test-BlankText -Text $otherClean) -and $testPath -ieq $otherClean) {
                & $showMessage "The CSV would replace the file already chosen as the $otherRole month CSV. Use a different file name." "File name"
                [void]$nameBox.Focus()
                return
            }

            # The scan must not be the same scan, and its launch time must fit the order, of the file already chosen for the other month.
            if (-not (Test-BlankText -Text $otherClean) -and (Test-Path -LiteralPath $otherClean -PathType Leaf)) {
                $otherInfo = $null

                try {
                    $otherInfo = Get-QualysCsvQuickInfo -Path $otherClean
                }
                catch {
                    $otherInfo = $null
                }

                $orderMessage = Get-QualysScanOrderProblem -Role $Role -Scan $state.Scan -OtherInfo $otherInfo

                if ($null -ne $orderMessage) {
                    $orderAnswer = [System.Windows.Forms.MessageBox]::Show($form, ($orderMessage + "`r`n`r`nDownload it anyway?"), "Check scan launch date", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)

                    if ($orderAnswer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
                }
            }

            # Qualys marks a scan as processed once its results are ready to download.
            if ($state.Scan.Processed -eq "0") {
                $processedAnswer = [System.Windows.Forms.MessageBox]::Show($form, "Qualys reports that this scan has not finished processing its results yet, so the download may fail or be incomplete.`r`n`r`nTry anyway?", "Scan results not ready", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)

                if ($processedAnswer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
            }

            if (-not (Test-Path -LiteralPath $folder -PathType Container)) {
                $createAnswer = [System.Windows.Forms.MessageBox]::Show($form, "The folder does not exist:`r`n`r`n$folder`r`n`r`nCreate it?", "Save folder", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question)

                if ($createAnswer -ne [System.Windows.Forms.DialogResult]::Yes) { return }

                [void](New-Item -ItemType Directory -Path $folder -Force -ErrorAction Stop)
            }

            # The folder must be writable before anything is requested from Qualys.
            $writeProblem = Test-FolderIsWritable -FolderPath $folder

            if ($null -ne $writeProblem) {
                & $showMessage "The folder cannot be written to:`r`n`r`n$folder`r`n`r`n$writeProblem" "Save folder"
                [void]$folderBox.Focus()
                return
            }

            # Everything that would be replaced.
            $existing = New-Object System.Collections.Generic.List[string]

            foreach ($key in $formats) {
                if ($key -eq "html") {
                    if ($unzip) {
                        $htmlFolder = Get-QualysHtmlFolderPath -Folder $folder -BaseName $baseName

                        if (Test-Path -LiteralPath $htmlFolder) {
                            [void]$existing.Add($htmlFolder + "  (folder and its contents)")
                        }
                    }
                    else {
                        $zipPath = Get-QualysTargetPath -Folder $folder -BaseName $baseName -FormatKey "html"

                        if (Test-Path -LiteralPath $zipPath) {
                            [void]$existing.Add($zipPath)
                        }
                    }
                }
                else {
                    $targetPath = Get-QualysTargetPath -Folder $folder -BaseName $baseName -FormatKey $key

                    if (Test-Path -LiteralPath $targetPath) {
                        [void]$existing.Add($targetPath)
                    }
                }
            }

            if ($existing.Count -gt 0) {
                $overwriteAnswer = [System.Windows.Forms.MessageBox]::Show($form, ("These already exist and will be replaced:`r`n`r`n{0}`r`n`r`nContinue?" -f ($existing -join "`r`n")), "Replace existing files", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Question, [System.Windows.Forms.MessageBoxDefaultButton]::Button2)

                if ($overwriteAnswer -ne [System.Windows.Forms.DialogResult]::Yes) { return }
            }

            $csvSource = "ScanResults"
            if ($csvSourceBox.SelectedIndex -eq 1) { $csvSource = "Report" }

            $state.Cancel = $false
            & $setBusy $true
            $busyStarted = $true

            & $log ("Starting the {0} month download into {1}" -f $Role, $folder)

            $results = @(Export-QualysScanFiles `
                -BaseUrl $BaseUrl `
                -AuthHeader $AuthHeader `
                -Scan $state.Scan `
                -Folder $folder `
                -BaseName $baseName `
                -FormatKeys $formats `
                -CsvSource $csvSource `
                -TemplateId $templateId `
                -Unzip $unzip `
                -Role $Role `
                -Pump $pump `
                -Log $log)

            Save-QualysSettings -BaseUrl $BaseUrl -Username $Username -DaysBack ([int]$daysBox.Value) -TemplateText $templateBox.Text -CsvSource $csvSource

            $saved = @($results | Where-Object { $_.Ok })
            $failed = @($results | Where-Object { -not $_.Ok })
            $summary = Get-QualysResultSummaryText -Results $results

            # Clear the busy state first; the form refuses to close while a download is running.
            & $setBusy $false
            $busyStarted = $false

            if ($saved.Count -eq 0) {
                $statusLabel.Text = "Nothing was downloaded. See the message for the full Qualys details."
                & $log ("Error: " + ($summary -replace "(\r?\n)+", " | "))
                & $showMessage $summary "Qualys download failed"
                return
            }

            $csvSaved = @($saved | Where-Object { $_.FormatKey -eq "csv" })

            if ($csvSaved.Count -gt 0) {
                $state.CsvPath = [string]$csvSaved[0].Path
            }

            $state.Files = @($saved | ForEach-Object { $_.Path })
            $state.Downloaded = $true
            $state.Days = [int]$daysBox.Value

            if ($failed.Count -eq 0) {
                $statusLabel.Text = "Download complete."
                [void][System.Windows.Forms.MessageBox]::Show($form, $summary, "Qualys download complete", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
            }
            else {
                $statusLabel.Text = "Download finished with problems. See the message for the full Qualys details."
                [void][System.Windows.Forms.MessageBox]::Show($form, $summary, "Qualys download finished with problems", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
            }

            $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
        }
        catch {
            if ($_.Exception.Message -eq $Script:QualysCancelMessage) {
                $statusLabel.Text = "Stopped. Files already saved were kept."
                & $log "Stopped by the user. Files already saved were kept. A report that was already requested stays in your Qualys Reports list."
            }
            else {
                $statusLabel.Text = "The download did not finish. See the message for the full details."
                & $log ("Error: " + ($_.Exception.Message -replace "(\r?\n)+", " | "))
                & $showMessage $_.Exception.Message "Qualys download failed"
            }
        }
        finally {
            if ($busyStarted) { & $setBusy $false }
        }
    })

    $closeButton.Add_Click({
        if ($state.Busy) {
            $state.Cancel = $true
            $statusLabel.Text = "Stopping..."
        }
        else {
            $form.Close()
        }
    })

    $form.Add_FormClosing({
        param($sender, $e)

        if ($state.Busy) {
            $state.Cancel = $true
            $e.Cancel = $true
        }
    })

    try {
        [void]$form.ShowDialog($Owner)
    }
    finally {
        $form.Dispose()
    }

    if (-not $state.Downloaded) {
        return $null
    }

    return [pscustomobject]@{
        CsvPath  = $state.CsvPath
        Files    = @($state.Files)
        DaysBack = $state.Days
    }
}

# ------------------------------------------------------------
# Main selection window
# ------------------------------------------------------------

function Show-CompareQualysCsvsWindow {
    param(
        [Parameter(Mandatory)]
        [string]$InitialDirectory,

        # The date and time this pass of the script started (yyyyMMdd_HHmm). It is the second part of the default output file name.
        [Parameter(Mandatory)]
        [string]$RunStamp,

        # Earlier selections, filled in when the window is shown again after a data warning or an error.
        [AllowNull()]
        [hashtable]$Prefill = $null
    )

    [System.Windows.Forms.Application]::EnableVisualStyles()

    $settings = Read-QualysSettings

    # The "UTC dates" choice, remembered from the last run. It decides whether worksheet and file names use the local or the UTC date.
    $Script:UseUtcDates = [bool]$settings.UseUtcDates

    # The newest CSV in the starting folder is offered as the default. Only the folder is listed; no file is read.
    $defaultCurrent = $null
    $defaultPrevious = $null

    try {
        $defaultCurrent = Get-NewestCsvFile -DirectoryPath $InitialDirectory

        if ($null -ne $defaultCurrent) {
            $defaultPrevious = Get-NextOldestCsvFile -DirectoryPath $defaultCurrent.DirectoryName -CurrentCsvFile $defaultCurrent
        }
    }
    catch {
        # The folder could not be listed (no permission, network drive gone). The boxes stay empty.
        Write-Host ("NOTE: the folder {0} could not be listed: {1}" -f $InitialDirectory, $_.Exception.Message) -ForegroundColor Yellow
        $defaultCurrent = $null
        $defaultPrevious = $null
    }

    # Mutable state shared with the event handlers.
    $state = @{
        Result         = $null
        PreviousAuto   = $true
        UpdatingPrior  = $false
        OutputAuto     = $true
        UpdatingOutput = $false
    }

    # Colors and symbols for the file status lines.
    $green = [System.Drawing.Color]::FromArgb(0, 128, 0)
    $red = [System.Drawing.Color]::FromArgb(192, 0, 0)
    $orange = [System.Drawing.Color]::FromArgb(204, 102, 0)
    $checkChar = [string][char]0x2713
    $crossChar = [string][char]0x2717
    $warnChar = [string][char]0x26A0

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Compare Qualys CSVs"
    $form.Font = New-Object System.Drawing.Font("Segoe UI", 9)
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::Dpi
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.ShowInTaskbar = $true
    $form.AutoSize = $true
    $form.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $form.Padding = New-Object System.Windows.Forms.Padding(14)

    $workingArea = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $form.MaximumSize = New-Object System.Drawing.Size($workingArea.Width, $workingArea.Height)
    $form.AutoScroll = $true

    $rowCount = 14
    $layout = New-Object System.Windows.Forms.TableLayoutPanel
    $layout.ColumnCount = 4
    $layout.RowCount = $rowCount
    $layout.AutoSize = $true
    $layout.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    [void]$layout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::AutoSize)))
    [void]$layout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::Absolute, 500)))
    [void]$layout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::AutoSize)))
    [void]$layout.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle([System.Windows.Forms.SizeType]::AutoSize)))

    for ($rowIndex = 0; $rowIndex -lt $rowCount; $rowIndex++) {
        [void]$layout.RowStyles.Add((New-Object System.Windows.Forms.RowStyle([System.Windows.Forms.SizeType]::AutoSize)))
    }

    $cellMargin = New-Object System.Windows.Forms.Padding(3, 6, 3, 6)
    $buttonMargin = New-Object System.Windows.Forms.Padding(3, 3, 3, 3)
    $left = [System.Windows.Forms.AnchorStyles]::Left

    # Row 0 - heading
    $heading = New-Object System.Windows.Forms.Label
    $heading.Text = "Choose the current and prior month Qualys CSV files, browse to them or download them from Qualys, and choose where to save the workbook."
    $heading.AutoSize = $true
    $heading.MaximumSize = New-Object System.Drawing.Size(760, 0)
    $heading.Margin = New-Object System.Windows.Forms.Padding(3, 3, 3, 10)
    $layout.Controls.Add($heading, 0, 0)
    $layout.SetColumnSpan($heading, 4)

    # Rows 1 and 3 - current and prior CSV: text box, Browse, From Qualys
    $makeFileRow = {
        param([string]$LabelText, [int]$Row)

        $label = New-Object System.Windows.Forms.Label
        $label.Text = $LabelText
        $label.AutoSize = $true
        $label.Anchor = $left
        $label.Margin = $cellMargin

        $box = New-Object System.Windows.Forms.TextBox
        $box.Dock = [System.Windows.Forms.DockStyle]::Fill
        $box.Margin = $cellMargin

        $browse = New-Object System.Windows.Forms.Button
        $browse.Text = "Browse..."
        $browse.AutoSize = $true
        $browse.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
        $browse.Anchor = $left
        $browse.Margin = $buttonMargin

        $qualys = New-Object System.Windows.Forms.Button
        $qualys.Text = "From Qualys..."
        $qualys.AutoSize = $true
        $qualys.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
        $qualys.Anchor = $left
        $qualys.Margin = $buttonMargin

        $layout.Controls.Add($label, 0, $Row)
        $layout.Controls.Add($box, 1, $Row)
        $layout.Controls.Add($browse, 2, $Row)
        $layout.Controls.Add($qualys, 3, $Row)

        return [pscustomobject]@{ Box = $box; Browse = $browse; Qualys = $qualys }
    }

    # A line under a path box with a symbol (green check, red cross, or warning) and a text.
    $makeStatusPanel = {
        param([int]$Row, [int]$FirstColumn, [int]$Span)

        $panel = New-Object System.Windows.Forms.FlowLayoutPanel
        $panel.FlowDirection = [System.Windows.Forms.FlowDirection]::LeftToRight
        $panel.WrapContents = $false
        $panel.AutoSize = $true
        $panel.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
        $panel.Margin = New-Object System.Windows.Forms.Padding(3, 0, 3, 4)
        $panel.Visible = $false

        $mark = New-Object System.Windows.Forms.Label
        $mark.AutoSize = $true
        $mark.Font = New-Object System.Drawing.Font("Segoe UI Symbol", 10, [System.Drawing.FontStyle]::Bold)
        $mark.Margin = New-Object System.Windows.Forms.Padding(0, 0, 4, 0)

        $text = New-Object System.Windows.Forms.Label
        $text.AutoSize = $true
        $text.MaximumSize = New-Object System.Drawing.Size(640, 0)
        $text.Margin = New-Object System.Windows.Forms.Padding(0, 2, 0, 0)

        [void]$panel.Controls.Add($mark)
        [void]$panel.Controls.Add($text)

        $layout.Controls.Add($panel, $FirstColumn, $Row)
        $layout.SetColumnSpan($panel, $Span)

        return [pscustomobject]@{ Panel = $panel; Mark = $mark; Text = $text }
    }

    $currentRow = & $makeFileRow "Current month CSV:" 1
    $currentStatus = & $makeStatusPanel 2 1 3
    $previousRow = & $makeFileRow "Prior month CSV:" 3
    $previousStatus = & $makeStatusPanel 4 1 3
    $networkStatus = & $makeStatusPanel 5 0 4

    $currentBox = $currentRow.Box
    $currentBrowse = $currentRow.Browse
    $currentQualys = $currentRow.Qualys
    $previousBox = $previousRow.Box
    $previousBrowse = $previousRow.Browse
    $previousQualys = $previousRow.Qualys

    # Row 6 - Output XLSX
    $outputLabel = New-Object System.Windows.Forms.Label
    $outputLabel.Text = "Output XLSX:"
    $outputLabel.AutoSize = $true
    $outputLabel.Anchor = $left
    $outputLabel.Margin = $cellMargin

    $outputBox = New-Object System.Windows.Forms.TextBox
    $outputBox.Dock = [System.Windows.Forms.DockStyle]::Fill
    $outputBox.Margin = $cellMargin

    $outputBrowse = New-Object System.Windows.Forms.Button
    $outputBrowse.Text = "Browse..."
    $outputBrowse.AutoSize = $true
    $outputBrowse.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $outputBrowse.Anchor = $left
    $outputBrowse.Margin = $buttonMargin

    $layout.Controls.Add($outputLabel, 0, 6)
    $layout.Controls.Add($outputBox, 1, 6)
    $layout.Controls.Add($outputBrowse, 2, 6)

    # UTC dates: worksheet names, downloaded file names, and the date in the default output name use the UTC date
    # of the scan launch instead of the local date.
    $utcCheck = New-Object System.Windows.Forms.CheckBox
    $utcCheck.Text = "UTC dates"
    $utcCheck.AutoSize = $true
    $utcCheck.Anchor = $left
    $utcCheck.Margin = $buttonMargin
    $utcCheck.Checked = [bool]$Script:UseUtcDates

    $utcTip = New-Object System.Windows.Forms.ToolTip
    $utcTip.SetToolTip($utcCheck, "Name the worksheets and the downloaded files after the UTC date of the scan launch instead of your local date.`r`nThe two differ for scans launched near midnight (9:30 PM in New York is already the next day in UTC).`r`nThe order check always compares exact times, so it is not affected.")

    $layout.Controls.Add($utcCheck, 3, 6)

    # Row 7 - separator
    $separator = New-Object System.Windows.Forms.Label
    $separator.AutoSize = $false
    $separator.Height = 2
    $separator.BorderStyle = [System.Windows.Forms.BorderStyle]::Fixed3D
    $separator.Dock = [System.Windows.Forms.DockStyle]::Fill
    $separator.Margin = New-Object System.Windows.Forms.Padding(3, 10, 3, 6)
    $layout.Controls.Add($separator, 0, 7)
    $layout.SetColumnSpan($separator, 4)

    # Row 8 - Qualys sign-in heading
    $signInHeading = New-Object System.Windows.Forms.Label
    $signInHeading.Text = "Qualys sign-in  (only needed for From Qualys...)"
    $signInHeading.AutoSize = $true
    $signInHeading.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
    $signInHeading.Margin = New-Object System.Windows.Forms.Padding(3, 3, 3, 3)
    $layout.Controls.Add($signInHeading, 0, 8)
    $layout.SetColumnSpan($signInHeading, 4)

    # Row 9 - platform
    $platformLabel = New-Object System.Windows.Forms.Label
    $platformLabel.Text = "Platform:"
    $platformLabel.AutoSize = $true
    $platformLabel.Anchor = $left
    $platformLabel.Margin = $cellMargin

    $platformBox = New-Object System.Windows.Forms.ComboBox
    $platformBox.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDown
    $platformBox.Dock = [System.Windows.Forms.DockStyle]::Fill
    $platformBox.Margin = $cellMargin

    foreach ($choice in $Script:QualysPlatformChoices) {
        [void]$platformBox.Items.Add($choice)
    }

    $layout.Controls.Add($platformLabel, 0, 9)
    $layout.Controls.Add($platformBox, 1, 9)

    # Row 10 - user name
    $userLabel = New-Object System.Windows.Forms.Label
    $userLabel.Text = "User name:"
    $userLabel.AutoSize = $true
    $userLabel.Anchor = $left
    $userLabel.Margin = $cellMargin

    $userBox = New-Object System.Windows.Forms.TextBox
    $userBox.Dock = [System.Windows.Forms.DockStyle]::Fill
    $userBox.Margin = $cellMargin

    $layout.Controls.Add($userLabel, 0, 10)
    $layout.Controls.Add($userBox, 1, 10)

    # Row 11 - password
    $passLabel = New-Object System.Windows.Forms.Label
    $passLabel.Text = "Password:"
    $passLabel.AutoSize = $true
    $passLabel.Anchor = $left
    $passLabel.Margin = $cellMargin

    $passBox = New-Object System.Windows.Forms.TextBox
    $passBox.UseSystemPasswordChar = $true
    $passBox.Dock = [System.Windows.Forms.DockStyle]::Fill
    $passBox.Margin = $cellMargin

    $layout.Controls.Add($passLabel, 0, 11)
    $layout.Controls.Add($passBox, 1, 11)

    # Row 12 - hint
    $signInHint = New-Object System.Windows.Forms.Label
    $signInHint.Text = "The password is used only while this window is open and is never saved."
    $signInHint.AutoSize = $true
    $signInHint.ForeColor = [System.Drawing.SystemColors]::GrayText
    $signInHint.Margin = New-Object System.Windows.Forms.Padding(3, 0, 3, 3)
    $layout.Controls.Add($signInHint, 1, 12)
    $layout.SetColumnSpan($signInHint, 3)

    # Row 13 - Action buttons
    $buttonPanel = New-Object System.Windows.Forms.FlowLayoutPanel
    $buttonPanel.FlowDirection = [System.Windows.Forms.FlowDirection]::RightToLeft
    $buttonPanel.WrapContents = $false
    $buttonPanel.AutoSize = $true
    $buttonPanel.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $buttonPanel.Dock = [System.Windows.Forms.DockStyle]::Fill
    $buttonPanel.Margin = New-Object System.Windows.Forms.Padding(3, 14, 3, 3)

    $cancelButton = New-Object System.Windows.Forms.Button
    $cancelButton.Text = "Exit"
    $cancelButton.AutoSize = $true
    $cancelButton.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $cancelButton.DialogResult = [System.Windows.Forms.DialogResult]::Cancel
    $cancelButton.Padding = New-Object System.Windows.Forms.Padding(10, 2, 10, 2)

    $runButton = New-Object System.Windows.Forms.Button
    $runButton.Text = "Create Workbook"
    $runButton.AutoSize = $true
    $runButton.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
    $runButton.Padding = New-Object System.Windows.Forms.Padding(10, 2, 10, 2)

    # RightToLeft flow: first control added sits farthest right.
    $buttonPanel.Controls.Add($cancelButton)
    $buttonPanel.Controls.Add($runButton)

    $layout.Controls.Add($buttonPanel, 0, 13)
    $layout.SetColumnSpan($buttonPanel, 4)

    $form.Controls.Add($layout)
    $form.AcceptButton = $runButton
    $form.CancelButton = $cancelButton

    # Tab order follows the visual order.
    $order = @($currentBox, $currentBrowse, $currentQualys, $previousBox, $previousBrowse, $previousQualys, $outputBox, $outputBrowse, $utcCheck, $platformBox, $userBox, $passBox, $buttonPanel)

    for ($i = 0; $i -lt $order.Count; $i++) {
        $order[$i].TabIndex = $i
    }

    $runButton.TabIndex = 0
    $cancelButton.TabIndex = 1

    # Defaults (text only; nothing is read)
    if ($null -ne $defaultCurrent) {
        $currentBox.Text = $defaultCurrent.FullName
    }

    if ($null -ne $defaultPrevious) {
        $state.UpdatingPrior = $true
        $previousBox.Text = $defaultPrevious.FullName
        $state.UpdatingPrior = $false
    }

    # The default output name has no launch date yet: nothing has been read. It is filled in when a current CSV is checked.
    $outputBox.Text = Join-Path -Path $InitialDirectory -ChildPath (Get-DefaultOutputFileName -Info $null -RunStamp $RunStamp)

    # When the window is shown again after a data check, the earlier selections are filled in.
    if ($null -ne $Prefill) {
        if ($Prefill.ContainsKey("Current") -and -not (Test-BlankText -Text ([string]$Prefill["Current"]))) {
            $currentBox.Text = [string]$Prefill["Current"]
        }

        if ($Prefill.ContainsKey("Previous") -and -not (Test-BlankText -Text ([string]$Prefill["Previous"]))) {
            $state.UpdatingPrior = $true
            $previousBox.Text = [string]$Prefill["Previous"]
            $state.UpdatingPrior = $false
            $state.PreviousAuto = $false
        }

        if ($Prefill.ContainsKey("Output") -and -not (Test-BlankText -Text ([string]$Prefill["Output"]))) {
            $prefillAuto = $Prefill.ContainsKey("OutputAuto") -and [bool]$Prefill["OutputAuto"]

            if ($prefillAuto) {
                # The name was the automatic one: keep its folder, and let the name be worked out again (new run time, current CSV).
                try {
                    $prefillFolder = [System.IO.Path]::GetDirectoryName([string]$Prefill["Output"])

                    if (-not (Test-BlankText -Text $prefillFolder)) {
                        $outputBox.Text = Join-Path -Path $prefillFolder -ChildPath (Get-DefaultOutputFileName -Info $null -RunStamp $RunStamp)
                    }
                }
                catch {
                    # Keep the default folder.
                }
            }
            else {
                $outputBox.Text = [string]$Prefill["Output"]
                $state.OutputAuto = $false
            }
        }
    }

    if (-not (Test-BlankText -Text $settings.BaseUrl)) {
        $platformBox.Text = $settings.BaseUrl
    }
    else {
        $platformBox.SelectedIndex = 0
    }

    $userBox.Text = $settings.Username

    # Re-derive the prior CSV default from the current CSV unless the user chose or typed a prior CSV.
    $refreshPrevious = {
        $cleanCurrent = Get-CleanPathText -Text $currentBox.Text

        if ((Test-BlankText -Text $cleanCurrent) -or -not (Test-Path -LiteralPath $cleanCurrent -PathType Leaf)) {
            return
        }

        if (-not $state.PreviousAuto -and -not (Test-BlankText -Text $previousBox.Text)) {
            return
        }

        $currentItem = Get-Item -LiteralPath $cleanCurrent -ErrorAction SilentlyContinue

        if ($null -eq $currentItem -or $currentItem.PSIsContainer) {
            return
        }

        $suggestedPrevious = Get-NextOldestCsvFile -DirectoryPath $currentItem.DirectoryName -CurrentCsvFile $currentItem

        $state.UpdatingPrior = $true

        if ($null -ne $suggestedPrevious) {
            $previousBox.Text = $suggestedPrevious.FullName
        }
        else {
            $previousBox.Text = ""
        }

        $state.UpdatingPrior = $false
        $state.PreviousAuto = $true
    }

    $showWarning = {
        param([string]$Text, [string]$Caption)

        [void][System.Windows.Forms.MessageBox]::Show($form, $Text, $Caption, [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Warning)
    }

    # Puts the default name (Results_<launch date>-<run time>.xlsx) in the output box, as long as the name was not edited by hand.
    # The folder that is in the box stays.
    $applyDefaultOutputName = {
        param($Info)

        if (-not $state.OutputAuto) {
            return
        }

        try {
            $folder = $InitialDirectory

            try {
                $boxFolder = [System.IO.Path]::GetDirectoryName((Get-CleanPathText -Text $outputBox.Text))

                if (-not (Test-BlankText -Text $boxFolder)) {
                    $folder = $boxFolder
                }
            }
            catch {
                # No folder in the box yet; the starting folder is used.
            }

            $newPath = Join-Path -Path $folder -ChildPath (Get-DefaultOutputFileName -Info $Info -RunStamp $RunStamp)

            if ($outputBox.Text -ne $newPath) {
                $state.UpdatingOutput = $true

                try {
                    $outputBox.Text = $newPath
                }
                finally {
                    $state.UpdatingOutput = $false
                }
            }
        }
        catch {
            # The name is a convenience; the box keeps what it had.
        }
    }

    # Updates one path box and the line under it: green check and green text when the file exists, red when it does not.
    $updateFileStatus = {
        param($Box, $StatusControls)

        $result = Get-QualysFileStatus -PathText $Box.Text

        switch ($result.Kind) {
            "Blank" {
                $Box.ForeColor = [System.Drawing.SystemColors]::WindowText
                $StatusControls.Panel.Visible = $false
            }
            "Ok" {
                $Box.ForeColor = $green
                $StatusControls.Mark.Text = $checkChar
                $StatusControls.Mark.ForeColor = $green
                $StatusControls.Text.Text = $result.Text
                $StatusControls.Text.ForeColor = $green
                $StatusControls.Panel.Visible = $true
            }
            "Missing" {
                $Box.ForeColor = $red
                $StatusControls.Mark.Text = $crossChar
                $StatusControls.Mark.ForeColor = $red
                $StatusControls.Text.Text = $result.Text
                $StatusControls.Text.ForeColor = $red
                $StatusControls.Panel.Visible = $true
            }
            default {
                $Box.ForeColor = $orange
                $StatusControls.Mark.Text = $warnChar
                $StatusControls.Mark.ForeColor = $orange
                $StatusControls.Text.Text = $result.Text
                $StatusControls.Text.ForeColor = $orange
                $StatusControls.Panel.Visible = $true
            }
        }

        return $result
    }

    # Refreshes both file status lines, the default output name, and the internal / external mismatch warning.
    $refreshStatuses = {
        $currentResult = & $updateFileStatus $currentBox $currentStatus
        $previousResult = & $updateFileStatus $previousBox $previousStatus

        if ($currentResult.Kind -eq "Ok") {
            & $applyDefaultOutputName $currentResult.Info
        }
        else {
            & $applyDefaultOutputName $null
        }

        $mismatch = $null

        if ($currentResult.Kind -eq "Ok" -and $previousResult.Kind -eq "Ok") {
            $mismatch = Get-NetworkMismatchText -CurrentProfile $currentResult.Info.Network -PreviousProfile $previousResult.Info.Network -Short
        }

        if ($null -ne $mismatch) {
            $networkStatus.Mark.Text = $warnChar
            $networkStatus.Mark.ForeColor = $orange
            $networkStatus.Text.Text = $mismatch
            $networkStatus.Text.ForeColor = $orange
            $networkStatus.Panel.Visible = $true
        }
        else {
            $networkStatus.Panel.Visible = $false
        }
    }

    # Changing the date basis redraws the status lines and the default output name (the launch times are exact; only the dates change).
    $utcCheck.Add_CheckedChanged({
        $Script:UseUtcDates = [bool]$utcCheck.Checked
        Save-QualysDatePreference

        try {
            & $refreshStatuses
        }
        catch {
            # The status line is informational only.
        }
    })

    # Typing or pasting a path refreshes the status after a short pause, so every keystroke does not read the file.
    $statusTimer = New-Object System.Windows.Forms.Timer
    $statusTimer.Interval = 450

    $statusTimer.Add_Tick({
        $statusTimer.Stop()

        try {
            & $refreshStatuses
        }
        catch {
            # The status line is informational only.
        }
    })

    $restartStatusTimer = {
        $statusTimer.Stop()
        $statusTimer.Start()
    }

    $currentBox.Add_TextChanged({
        & $restartStatusTimer
    })

    $previousBox.Add_TextChanged({
        if (-not $state.UpdatingPrior) {
            $state.PreviousAuto = $false
        }

        & $restartStatusTimer
    })

    # Editing the output name by hand turns the automatic name off.
    $outputBox.Add_TextChanged({
        if (-not $state.UpdatingOutput) {
            $state.OutputAuto = $false
        }
    })

    $currentBox.Add_Leave({
        try {
            & $refreshPrevious
        }
        catch {
            # Default suggestion only; ignore failures.
        }
    })

    $currentBrowse.Add_Click({
        try {
            $dialog = New-Object System.Windows.Forms.OpenFileDialog

            try {
                $dialog.Title = "Select the CURRENT month CSV file"
                $dialog.Filter = "CSV files (*.csv)|*.csv|All files (*.*)|*.*"
                $dialog.FilterIndex = 1
                $dialog.Multiselect = $false
                $dialog.CheckFileExists = $true
                $dialog.CheckPathExists = $true
                $dialog.InitialDirectory = Get-ExistingFolderFromPathText -Text $currentBox.Text -Fallback $InitialDirectory

                $existingText = Get-CleanPathText -Text $currentBox.Text

                if (-not (Test-BlankText -Text $existingText) -and (Test-Path -LiteralPath $existingText -PathType Leaf)) {
                    $dialog.FileName = $existingText
                }

                if ($dialog.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {
                    $currentBox.Text = $dialog.FileName
                    & $refreshPrevious
                    & $refreshStatuses
                }
            }
            finally {
                $dialog.Dispose()
            }
        }
        catch {
            & $showWarning $_.Exception.Message "Browse failed"
        }
    })

    $previousBrowse.Add_Click({
        try {
            $dialog = New-Object System.Windows.Forms.OpenFileDialog

            try {
                $dialog.Title = "Select the PRIOR month CSV file"
                $dialog.Filter = "CSV files (*.csv)|*.csv|All files (*.*)|*.*"
                $dialog.FilterIndex = 1
                $dialog.Multiselect = $false
                $dialog.CheckFileExists = $true
                $dialog.CheckPathExists = $true

                $startFolder = Get-ExistingFolderFromPathText -Text $currentBox.Text -Fallback $InitialDirectory
                $dialog.InitialDirectory = Get-ExistingFolderFromPathText -Text $previousBox.Text -Fallback $startFolder

                $existingText = Get-CleanPathText -Text $previousBox.Text

                if (-not (Test-BlankText -Text $existingText) -and (Test-Path -LiteralPath $existingText -PathType Leaf)) {
                    $dialog.FileName = $existingText
                }

                if ($dialog.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {
                    $previousBox.Text = $dialog.FileName
                    $state.PreviousAuto = $false
                    & $refreshStatuses
                }
            }
            finally {
                $dialog.Dispose()
            }
        }
        catch {
            & $showWarning $_.Exception.Message "Browse failed"
        }
    })

    $outputBrowse.Add_Click({
        try {
            $dialog = New-Object System.Windows.Forms.SaveFileDialog

            try {
                $dialog.Title = "Save the comparison workbook as"
                $dialog.Filter = "Excel workbook (*.xlsx)|*.xlsx"
                $dialog.FilterIndex = 1
                $dialog.DefaultExt = "xlsx"
                $dialog.AddExtension = $true
                $dialog.OverwritePrompt = $true
                $dialog.CheckPathExists = $true
                $dialog.InitialDirectory = Get-ExistingFolderFromPathText -Text $outputBox.Text -Fallback $InitialDirectory

                $existingOutput = Get-CleanPathText -Text $outputBox.Text

                if (-not (Test-BlankText -Text $existingOutput)) {
                    $existingOutputName = [System.IO.Path]::GetFileName($existingOutput)

                    if (-not (Test-BlankText -Text $existingOutputName)) {
                        $dialog.FileName = $existingOutputName
                    }
                }

                if ($dialog.ShowDialog($form) -eq [System.Windows.Forms.DialogResult]::OK) {
                    # Choosing a name in the dialog is an edit by hand, so the automatic name stops changing.
                    $outputBox.Text = $dialog.FileName
                }
            }
            finally {
                $dialog.Dispose()
            }
        }
        catch {
            & $showWarning $_.Exception.Message "Browse failed"
        }
    })

    # From Qualys... for either row. Checks the sign-in fields, then opens the scan picker.
    $startQualysDownload = {
        param([string]$Role)

        $auth = $null

        try {
            if (Test-BlankText -Text $platformBox.Text) {
                & $showWarning "Choose or enter the Qualys platform in the Qualys sign-in section." "Qualys sign-in"
                [void]$platformBox.Focus()
                return
            }

            if (Test-BlankText -Text $userBox.Text) {
                & $showWarning "Enter your Qualys user name in the Qualys sign-in section." "Qualys sign-in"
                [void]$userBox.Focus()
                return
            }

            if ([string]::IsNullOrEmpty($passBox.Text)) {
                & $showWarning "Enter your Qualys password in the Qualys sign-in section." "Qualys sign-in"
                [void]$passBox.Focus()
                return
            }

            $baseUrl = Get-QualysBaseUrl -Text $platformBox.Text

            # The password is sent to this address. An address that is not a Qualys cloud address must be confirmed (once per session).
            $hostKey = $baseUrl.ToLowerInvariant()

            if (-not (Test-QualysKnownHost -BaseUrl $baseUrl) -and -not $Script:QualysApprovedHosts.ContainsKey($hostKey)) {
                $hostAnswer = [System.Windows.Forms.MessageBox]::Show(
                    $form,
                    ("This address is not a known Qualys cloud address (qualys.com, qualys.eu, qualys.in, qualys.ca):`r`n`r`n{0}`r`n`r`nYour Qualys user name and password would be sent to it. Only continue if it is your organization's own Qualys (private cloud) server.`r`n`r`nSend the credentials to this address?" -f $baseUrl),
                    "Check the Qualys address",
                    [System.Windows.Forms.MessageBoxButtons]::YesNo,
                    [System.Windows.Forms.MessageBoxIcon]::Warning,
                    [System.Windows.Forms.MessageBoxDefaultButton]::Button2
                )

                if ($hostAnswer -ne [System.Windows.Forms.DialogResult]::Yes) {
                    [void]$platformBox.Focus()
                    return
                }

                $Script:QualysApprovedHosts[$hostKey] = $true
            }

            $auth = Get-QualysAuthHeader -Username $userBox.Text -Password $passBox.Text

            if ($Role -eq "current") {
                $targetBox = $currentBox
                $otherBox = $previousBox
            }
            else {
                $targetBox = $previousBox
                $otherBox = $currentBox
            }

            $otherFolder = Get-ExistingFolderFromPathText -Text $otherBox.Text -Fallback $InitialDirectory
            $startFolder = Get-ExistingFolderFromPathText -Text $targetBox.Text -Fallback $otherFolder

            $downloaded = Show-QualysDownloadDialog `
                -Owner $form `
                -Role $Role `
                -BaseUrl $baseUrl `
                -AuthHeader $auth `
                -Username $userBox.Text.Trim() `
                -InitialFolder $startFolder `
                -OtherPath $otherBox.Text

            if ($null -eq $downloaded) {
                return
            }

            # Only a downloaded CSV can be used for the comparison. HTML, XML, and PDF files are just saved.
            if (Test-BlankText -Text $downloaded.CsvPath) {
                return
            }

            if ($Role -eq "current") {
                $currentBox.Text = $downloaded.CsvPath
                & $refreshPrevious
            }
            else {
                $state.UpdatingPrior = $true
                $previousBox.Text = $downloaded.CsvPath
                $state.UpdatingPrior = $false
                $state.PreviousAuto = $false
            }

            & $refreshStatuses
        }
        catch {
            & $showWarning $_.Exception.Message "Qualys download"
        }
        finally {
            # The sign-in header is not needed any more.
            $auth = $null
        }
    }

    $currentQualys.Add_Click({ & $startQualysDownload "current" })
    $previousQualys.Add_Click({ & $startQualysDownload "prior" })

    $runButton.Add_Click({
        try {
            # With the default output name, make sure it carries the launch date of the current CSV (the box may still say "undated").
            if ($state.OutputAuto) {
                $currentNow = Get-QualysFileStatus -PathText $currentBox.Text

                if ($currentNow.Kind -eq "Ok") {
                    & $applyDefaultOutputName $currentNow.Info
                }
            }

            $validation = Test-CompareQualysSelections `
                -CurrentPath $currentBox.Text `
                -PreviousPath $previousBox.Text `
                -OutputPath $outputBox.Text

            if (-not $validation.IsValid) {
                & $showWarning $validation.Message "Check your selections"

                switch ($validation.FocusField) {
                    "Current"  { [void]$currentBox.Focus() }
                    "Previous" { [void]$previousBox.Focus() }
                    "Output"   { [void]$outputBox.Focus() }
                }

                return
            }

            # Check 1: expected column layout. The script reads columns by position.
            if ($validation.Warnings.Count -gt 0) {
                $layoutMessage = "The column layout does not match what this script expects:`r`n`r`n" +
                    ($validation.Warnings -join "`r`n") +
                    "`r`n`r`nThe script reads columns by position, so results may be wrong if these columns have moved.`r`n`r`nContinue anyway?"

                $layoutAnswer = [System.Windows.Forms.MessageBox]::Show(
                    $form,
                    $layoutMessage,
                    "Check CSV column layout",
                    [System.Windows.Forms.MessageBoxButtons]::YesNo,
                    [System.Windows.Forms.MessageBoxIcon]::Warning,
                    [System.Windows.Forms.MessageBoxDefaultButton]::Button2
                )

                if ($layoutAnswer -ne [System.Windows.Forms.DialogResult]::Yes) {
                    [void]$currentBox.Focus()
                    return
                }
            }

            # A long output path may not save in Excel.
            if (-not (Test-BlankText -Text $validation.PathWarning)) {
                $pathAnswer = [System.Windows.Forms.MessageBox]::Show(
                    $form,
                    $validation.PathWarning,
                    "Check the output path",
                    [System.Windows.Forms.MessageBoxButtons]::YesNo,
                    [System.Windows.Forms.MessageBoxIcon]::Warning,
                    [System.Windows.Forms.MessageBoxDefaultButton]::Button2
                )

                if ($pathAnswer -ne [System.Windows.Forms.DialogResult]::Yes) {
                    [void]$outputBox.Focus()
                    return
                }
            }

            # The order of the two scans (prior month older than current month) is checked after both files are read,
            # together with the other data checks, so it uses the launch times found in every row.

            if ($validation.OutputFolderMissing) {
                $createAnswer = [System.Windows.Forms.MessageBox]::Show(
                    $form,
                    "The output folder does not exist:`r`n`r`n$($validation.OutputFolder)`r`n`r`nCreate it?",
                    "Create output folder",
                    [System.Windows.Forms.MessageBoxButtons]::YesNo,
                    [System.Windows.Forms.MessageBoxIcon]::Question
                )

                if ($createAnswer -ne [System.Windows.Forms.DialogResult]::Yes) {
                    [void]$outputBox.Focus()
                    return
                }

                try {
                    [void](New-Item -ItemType Directory -Path $validation.OutputFolder -Force -ErrorAction Stop)
                }
                catch {
                    & $showWarning "The output folder could not be created:`r`n`r`n$($validation.OutputFolder)`r`n`r`n$($_.Exception.Message)" "Output folder"
                    [void]$outputBox.Focus()
                    return
                }
            }

            if ($validation.OutputExists) {
                $overwriteAnswer = [System.Windows.Forms.MessageBox]::Show(
                    $form,
                    "The output file already exists:`r`n`r`n$($validation.OutputPath)`r`n`r`nOverwrite it?",
                    "Overwrite output file",
                    [System.Windows.Forms.MessageBoxButtons]::YesNo,
                    [System.Windows.Forms.MessageBoxIcon]::Question
                )

                if ($overwriteAnswer -ne [System.Windows.Forms.DialogResult]::Yes) {
                    [void]$outputBox.Focus()
                    return
                }
            }

            $validation.OutputAuto = [bool]$state.OutputAuto
            $state.Result = $validation
            $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
        }
        catch {
            [void][System.Windows.Forms.MessageBox]::Show($form, $_.Exception.Message, "Unexpected error", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Error)
        }
    })

    $form.Add_Shown({
        # Bring the window to the front (Excel may have just opened a workbook).
        $form.TopMost = $true
        $form.Activate()
        $form.TopMost = $false

        # No file is checked when the window first opens. The status lines appear when a file is typed, browsed to, or
        # downloaded. The only exception is when the window is shown again after a warning, to show the earlier selections.
        if ($null -ne $Prefill) {
            try {
                & $refreshStatuses
            }
            catch {
                # The status line is informational only.
            }
        }

        [void]$runButton.Focus()
    })

    try {
        $dialogResult = $form.ShowDialog()
    }
    finally {
        $statusTimer.Stop()
        $statusTimer.Dispose()
        $passBox.Text = ""
        $form.Dispose()
    }

    if ($dialogResult -ne [System.Windows.Forms.DialogResult]::OK) {
        return $null
    }

    return $state.Result
}

# ------------------------------------------------------------
# CSV import and data checks
# ------------------------------------------------------------

function Get-SafeWorksheetName {
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [string[]]$ExistingNames = @()
    )

    $safeName = $Name -replace '[:\\/\?\*\[\]]', "_"
    $safeName = $safeName.Trim()

    if (Test-BlankText -Text $safeName) {
        $safeName = "Sheet"
    }

    if ($safeName.Length -gt 31) {
        $safeName = $safeName.Substring(0, 31)
    }

    $baseName = $safeName
    $counter = 1

    while ($ExistingNames -contains $safeName) {
        $suffix = "_$counter"
        $maxBaseLength = 31 - $suffix.Length

        if ($baseName.Length -gt $maxBaseLength) {
            $safeName = $baseName.Substring(0, $maxBaseLength) + $suffix
        }
        else {
            $safeName = $baseName + $suffix
        }

        $counter++
    }

    return $safeName
}

function Get-RowValue {
    param(
        [Parameter(Mandatory)]
        [object]$Row,

        [Parameter(Mandatory)]
        [int]$Index
    )

    if ($null -eq $Row) {
        return $null
    }

    if ($Index -lt 0) {
        return $null
    }

    if ($Index -ge $Row.Count) {
        return $null
    }

    return $Row[$Index]
}

function Get-NormalizedType {
    param(
        [AllowNull()]
        [object]$TypeValue
    )

    if ($null -eq $TypeValue) {
        return ""
    }

    return ([string]$TypeValue).Trim()
}

# Regular expressions used for every row. They are created once, not once per row.
$Script:QualysIpv4Regex = New-Object System.Text.RegularExpressions.Regex('^\d{1,3}(\.\d{1,3}){3}$')
$Script:QualysIpv6Regex = New-Object System.Text.RegularExpressions.Regex('^[0-9A-Fa-f:]*:[0-9A-Fa-f:.]*$')
$Script:QualysQidRegex = New-Object System.Text.RegularExpressions.Regex('^\d+$')

# The comparison key is made of columns 1, 6, 8, 9 and 10 (IP, QID, Type, Severity, Port), joined with this character.
$Script:ComparisonKeySeparator = [string][char]31

function Get-InternalCsvContentStartingAtHeader {
    param(
        [Parameter(Mandatory)]
        [string]$CsvPath
    )

    $stream = $null
    $reader = $null

    try {
        # Shared read access so the file can still be imported if it is open in Excel.
        $stream = New-Object System.IO.FileStream(
            $CsvPath,
            [System.IO.FileMode]::Open,
            [System.IO.FileAccess]::Read,
            [System.IO.FileShare]::ReadWrite
        )
        $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::UTF8, $true)
        $content = $reader.ReadToEnd()
    }
    finally {
        if ($null -ne $reader) { $reader.Dispose() }
        if ($null -ne $stream) { $stream.Dispose() }
    }

    if ($content.Length -gt 0 -and $content[0] -eq [char]0xFEFF) {
        $content = $content.Substring(1)
    }

    $pattern = '(?mi)' + $Script:QualysHeaderLinePattern
    $match = [System.Text.RegularExpressions.Regex]::Match($content, $pattern)

    if (-not $match.Success) {
        throw ('Could not find a header line beginning with IP,DNS in file: ' + $CsvPath)
    }

    # Most files start with the header, so the whole text does not need to be copied.
    if ($match.Index -eq 0) {
        return $content
    }

    return $content.Substring($match.Index)
}

function Test-QualysDataRow {
    <#
        A data row has an IP address (IPv4 or IPv6) in column A and a numeric QID in column F.
        Anything else at the end of the file (report footer, summary lines, blank-ish rows) is not data.
    #>
    param(
        [AllowNull()]
        [object]$Row
    )

    if ($null -eq $Row -or $Row.Length -lt 6) {
        return $false
    }

    $ip = ([string]$Row[0]).Trim()
    $qid = ([string]$Row[5]).Trim()

    $isIp = $Script:QualysIpv4Regex.IsMatch($ip) -or $Script:QualysIpv6Regex.IsMatch($ip)

    return ($isIp -and $Script:QualysQidRegex.IsMatch($qid))
}

function Get-RowKeys {
    # One comparison key per row (index 0 is the header and has no key). Built once and reused by every later step.
    param(
        [Parameter(Mandatory)]
        [object]$Rows
    )

    $keys = New-Object 'string[]' $Rows.Count
    $separator = $Script:ComparisonKeySeparator

    for ($i = 1; $i -lt $Rows.Count; $i++) {
        $row = $Rows[$i]
        $count = $row.Length

        $k0 = ""
        $k5 = ""
        $k7 = ""
        $k8 = ""
        $k9 = ""

        if ($count -gt 0 -and $null -ne $row[0]) { $k0 = [string]$row[0] }
        if ($count -gt 5 -and $null -ne $row[5]) { $k5 = [string]$row[5] }
        if ($count -gt 7 -and $null -ne $row[7]) { $k7 = [string]$row[7] }
        if ($count -gt 8 -and $null -ne $row[8]) { $k8 = [string]$row[8] }
        if ($count -gt 9 -and $null -ne $row[9]) { $k9 = [string]$row[9] }

        $keys[$i] = $k0 + $separator + $k5 + $separator + $k7 + $separator + $k8 + $separator + $k9
    }

    return ,$keys
}

function Read-InternalCsvRows {
    param(
        [Parameter(Mandatory)]
        [string]$CsvPath
    )

    $fileSize = [long](Get-Item -LiteralPath $CsvPath).Length

    # 32-bit Windows PowerShell can use only about 2 GB of memory in total, and a CSV needs several times its size.
    if (-not [Environment]::Is64BitProcess -and $fileSize -gt 157286400) {
        throw ("This CSV is {0} and this PowerShell window is 32-bit (Windows PowerShell x86), which runs out of memory on large files. Start the 64-bit 'Windows PowerShell' and run the script again.`r`n{1}" -f (Format-ByteCount -Bytes $fileSize), $CsvPath)
    }

    try {
        $csvContent = Get-InternalCsvContentStartingAtHeader -CsvPath $CsvPath
    }
    catch [System.OutOfMemoryException] {
        throw ("There is not enough memory to read this CSV ({0}). Close other programs and try again.`r`n{1}" -f (Format-ByteCount -Bytes $fileSize), $CsvPath)
    }

    $stringReader = $null
    $parser = $null
    $rows = New-Object System.Collections.Generic.List[object]

    try {
        $stringReader = New-Object System.IO.StringReader($csvContent)
        $parser = New-Object Microsoft.VisualBasic.FileIO.TextFieldParser($stringReader)

        $parser.TextFieldType = [Microsoft.VisualBasic.FileIO.FieldType]::Delimited
        $parser.SetDelimiters(",")
        $parser.HasFieldsEnclosedInQuotes = $true
        $parser.TrimWhiteSpace = $false

        while (-not $parser.EndOfData) {
            $fields = $parser.ReadFields()
            [void]$rows.Add($fields)
        }
    }
    catch [Microsoft.VisualBasic.FileIO.MalformedLineException] {
        throw ("The CSV could not be parsed (bad quoting or line structure) near line {0} after the header in file: {1}" -f $_.Exception.LineNumber, $CsvPath)
    }
    catch [System.OutOfMemoryException] {
        throw ("There is not enough memory to read this CSV ({0}) after {1} rows. Close other programs and try again.`r`n{2}" -f (Format-ByteCount -Bytes $fileSize), $rows.Count, $CsvPath)
    }
    finally {
        if ($null -ne $parser) {
            $parser.Close()
            $parser.Dispose()
        }

        if ($null -ne $stringReader) {
            $stringReader.Close()
            $stringReader.Dispose()
        }

        # The raw text can be very large; let it go before the rows are processed.
        $csvContent = $null
    }

    # Remove trailing rows that are not data rows (for example a report footer).
    # A file that ends with a real data row loses nothing.
    $removedRows = New-Object System.Collections.Generic.List[object]

    while ($rows.Count -gt 1 -and -not (Test-QualysDataRow -Row $rows[$rows.Count - 1])) {
        $removedRows.Insert(0, $rows[$rows.Count - 1])
        $rows.RemoveAt($rows.Count - 1)
    }

    $headerColumnCount = 0
    $headerFields = @()

    if ($rows.Count -gt 0) {
        $headerFields = @($rows[0])
        $headerColumnCount = $headerFields.Count
    }

    # One pass over the data rows: field counts, rows that are not data rows, and the count of every Type.
    $wrongColumnCountRows = 0
    $nonDataRowsInside = 0
    $typeCounts = @{}
    $ipv4 = $Script:QualysIpv4Regex
    $ipv6 = $Script:QualysIpv6Regex
    $qidRegex = $Script:QualysQidRegex

    for ($i = 1; $i -lt $rows.Count; $i++) {
        $row = $rows[$i]
        $count = $row.Length

        if ($count -ne $headerColumnCount) {
            $wrongColumnCountRows++
        }

        $typeText = ""

        if ($count -gt 7 -and $null -ne $row[7]) {
            $typeText = ([string]$row[7]).Trim()
        }

        if ($typeText.Length -eq 0) {
            $typeText = "(blank)"
        }

        if ($typeCounts.ContainsKey($typeText)) {
            $typeCounts[$typeText]++
        }
        else {
            $typeCounts[$typeText] = 1
        }

        $isData = $false

        if ($count -ge 6) {
            $ipText = ([string]$row[0]).Trim()
            $qidText = ([string]$row[5]).Trim()
            $isData = ($ipv4.IsMatch($ipText) -or $ipv6.IsMatch($ipText)) -and $qidRegex.IsMatch($qidText)
        }

        if (-not $isData) {
            $nonDataRowsInside++
        }
    }

    $removedPreview = @(
        foreach ($removedRow in $removedRows) {
            $text = (@($removedRow) -join ",")

            if ($text.Length -gt 80) {
                $text = $text.Substring(0, 80) + "..."
            }

            $text
        }
    )

    # Comparison keys, built once. The key sets are used by the "rows in common" check and by the Comparison worksheet.
    $rowKeys = Get-RowKeys -Rows $rows
    $keySet = New-Object 'System.Collections.Generic.HashSet[string]'

    for ($i = 1; $i -lt $rowKeys.Length; $i++) {
        [void]$keySet.Add($rowKeys[$i])
    }

    return [pscustomobject]@{
        Rows                 = $rows
        RowKeys              = $rowKeys
        KeySet               = $keySet
        HeaderFields         = $headerFields
        ColumnCount          = $headerColumnCount
        DataRowCount         = [Math]::Max(0, $rows.Count - 1)
        FooterRowsRemoved    = $removedRows.Count
        FooterPreview        = $removedPreview
        WrongColumnCountRows = $wrongColumnCountRows
        NonDataRowsInside    = $nonDataRowsInside
        TypeCounts           = $typeCounts
    }
}

function Get-TypeCountText {
    # "Ig 36, Vuln 1" style summary of the Type column, from the counts made when the file was read.
    param(
        [Parameter(Mandatory)]
        [hashtable]$TypeCounts
    )

    if ($TypeCounts.Count -eq 0) {
        return "none"
    }

    $parts = foreach ($key in ($TypeCounts.Keys | Sort-Object)) {
        "{0} {1}" -f $key, $TypeCounts[$key]
    }

    return ($parts -join ", ")
}

function Get-VulnPracticeCount {
    # Number of Vuln and Practice rows, from the counts made when the file was read. (The keys are not case sensitive.)
    param(
        [Parameter(Mandatory)]
        [hashtable]$TypeCounts
    )

    $count = 0

    foreach ($name in @("Vuln", "Practice")) {
        if ($TypeCounts.ContainsKey($name)) {
            $count += [int]$TypeCounts[$name]
        }
    }

    return $count
}

function Write-CsvImportSummary {
    param(
        [Parameter(Mandatory)]
        [string]$Label,

        [Parameter(Mandatory)]
        [System.IO.FileInfo]$CsvFile,

        [Parameter(Mandatory)]
        [object]$Data,

        [AllowNull()]
        [object]$Info = $null,

        [AllowNull()]
        [object]$NetworkProfile = $null
    )

    Write-Host ("{0}: {1}" -f $Label, $CsvFile.Name) -ForegroundColor Green
    Write-Host ("    Columns: {0}; data rows: {1} ({2})" -f $Data.ColumnCount, $Data.DataRowCount, (Get-TypeCountText -TypeCounts $Data.TypeCounts)) -ForegroundColor Gray

    if ($null -ne $Info) {
        Write-Host ("    {0}" -f (Get-QualysInfoLine -Info $Info)) -ForegroundColor Gray
    }

    if ($null -ne $NetworkProfile) {
        Write-Host ("    Network: {0}" -f $NetworkProfile.Text) -ForegroundColor Gray
    }

    if ($Data.FooterRowsRemoved -gt 0) {
        Write-Host ("    Non-data rows removed from the end of the file: {0}" -f $Data.FooterRowsRemoved) -ForegroundColor Gray

        foreach ($previewLine in $Data.FooterPreview) {
            Write-Host ("        {0}" -f $previewLine) -ForegroundColor DarkGray
        }
    }
    else {
        Write-Host "    No footer detected; the last row is a data row and was kept." -ForegroundColor Gray
    }

    if ($Data.WrongColumnCountRows -gt 0) {
        Write-Host ("    WARNING: {0} data row(s) do not have {1} fields." -f $Data.WrongColumnCountRows, $Data.ColumnCount) -ForegroundColor Yellow
    }

    if ($Data.NonDataRowsInside -gt 0) {
        Write-Host ("    WARNING: {0} row(s) inside the file do not have an IP address and numeric QID." -f $Data.NonDataRowsInside) -ForegroundColor Yellow
    }
}

function Get-SharedKeyCount {
    # How many comparison keys appear in both files. Uses the key sets built when the files were read.
    param(
        [Parameter(Mandatory)]
        [object]$CurrentKeySet,

        [Parameter(Mandatory)]
        [object]$PreviousKeySet
    )

    # Copy one set and keep only what the other contains.
    $overlap = [System.Collections.Generic.HashSet[string]]::new([System.Collections.Generic.IEnumerable[string]]$PreviousKeySet)
    $overlap.IntersectWith([System.Collections.Generic.IEnumerable[string]]$CurrentKeySet)

    return [int]$overlap.Count
}

function Get-CsvLogicChecks {
    <#
        Warnings: the user must confirm before the workbook is built.
        Notes:    informational console messages only.
    #>
    param(
        [Parameter(Mandatory)]
        [object]$CurrentData,

        [Parameter(Mandatory)]
        [object]$PreviousData,

        [AllowNull()]
        [object]$CurrentProfile = $null,

        [AllowNull()]
        [object]$PreviousProfile = $null,

        [AllowNull()]
        [object]$CurrentInfo = $null,

        [AllowNull()]
        [object]$PreviousInfo = $null
    )

    $warnings = New-Object System.Collections.Generic.List[string]
    $notes = New-Object System.Collections.Generic.List[string]

    if ($CurrentData.DataRowCount -eq 0) {
        [void]$warnings.Add("The current month CSV has a header but no data rows.")
    }

    if ($PreviousData.DataRowCount -eq 0) {
        [void]$warnings.Add("The prior month CSV has a header but no data rows.")
    }

    if ($CurrentData.ColumnCount -ne $PreviousData.ColumnCount) {
        [void]$warnings.Add(("The CSV headers have a different number of columns (current: {0}, prior: {1})." -f $CurrentData.ColumnCount, $PreviousData.ColumnCount))
    }

    # The prior month must be older than the current month. This uses the launch times found in every row of both files.
    if ($null -ne $CurrentInfo -and $null -ne $PreviousInfo) {
        $orderProblem = Get-LaunchOrderProblem -CurrentInfo $CurrentInfo -PreviousInfo $PreviousInfo

        if ($null -ne $orderProblem) {
            [void]$warnings.Add($orderProblem)
        }
        else {
            $gapNote = Get-LaunchGapNote -CurrentInfo $CurrentInfo -PreviousInfo $PreviousInfo

            if ($null -ne $gapNote) {
                [void]$notes.Add($gapNote)
            }
        }
    }

    # Internal and external scans cover different networks.
    $mismatchText = Get-NetworkMismatchText -CurrentProfile $CurrentProfile -PreviousProfile $PreviousProfile

    if ($null -ne $mismatchText) {
        [void]$warnings.Add($mismatchText)
    }

    if ($CurrentData.DataRowCount -gt 0 -and $PreviousData.DataRowCount -gt 0) {
        $shared = Get-SharedKeyCount -CurrentKeySet $CurrentData.KeySet -PreviousKeySet $PreviousData.KeySet

        if ($shared -eq 0) {
            [void]$warnings.Add("The two CSV files have no rows in common (matching IP, QID, Type, Severity, and Port). They may be different scan types, different clients, or the wrong files, so the Changes sheet would list every row.")
        }
        else {
            [void]$notes.Add(("{0} row key(s) appear in both CSV files." -f $shared))
        }
    }

    if ((Get-VulnPracticeCount -TypeCounts $CurrentData.TypeCounts) -eq 0) {
        [void]$notes.Add("The current CSV has no Vuln or Practice rows, so the Stats worksheets and charts will be empty (Ig rows are not included in Stats).")
    }

    if ((Get-VulnPracticeCount -TypeCounts $PreviousData.TypeCounts) -eq 0) {
        [void]$notes.Add("The prior CSV has no Vuln or Practice rows, so every item in the Stats tables will show as new.")
    }

    return [pscustomobject]@{
        Warnings = $warnings
        Notes    = $notes
    }
}

function Get-OutputRowFromCsvRow {
    param(
        [Parameter(Mandatory)]
        [string]$WorksheetName,

        [Parameter(Mandatory)]
        [object]$Row
    )

    return @(
        $WorksheetName,
        (Get-RowValue -Row $Row -Index 0),
        (Get-RowValue -Row $Row -Index 5),
        (Get-RowValue -Row $Row -Index 6),
        (Get-RowValue -Row $Row -Index 7),
        (Get-RowValue -Row $Row -Index 8),
        (Get-RowValue -Row $Row -Index 9),
        (Get-RowValue -Row $Row -Index 16),
        (Get-RowValue -Row $Row -Index 24)
    )
}

function Get-ComparisonHeader {
    param(
        [AllowNull()]
        [object]$HeaderRow
    )

    $columnIndexes = @(0, 5, 6, 7, 8, 9, 16, 24)
    $fallbackNames = @("A", "F", "G", "H", "I", "J", "Q", "Y")
    $headers = New-Object System.Collections.Generic.List[object]

    [void]$headers.Add("Only In Worksheet")

    for ($i = 0; $i -lt $columnIndexes.Count; $i++) {
        $headerValue = $null

        if ($null -ne $HeaderRow) {
            $headerValue = Get-RowValue -Row $HeaderRow -Index $columnIndexes[$i]
        }

        if ($null -eq $headerValue -or ([string]$headerValue).Trim().Length -eq 0) {
            [void]$headers.Add($fallbackNames[$i])
        }
        else {
            [void]$headers.Add([string]$headerValue)
        }
    }

    return ,$headers
}

# ------------------------------------------------------------
# Excel worksheet writers
# ------------------------------------------------------------

# Excel limits one cell to 32,767 characters, and it reads text that starts with = + - or @ as a formula.
# Cells that would break either rule are adjusted when the rows are written, and the counts are reported at the end.
$Script:ExcelMaxCellLength = 32767
$Script:CellsTruncatedCount = 0
$Script:CellsEscapedCount = 0

function Write-RowsToWorksheet {
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [Parameter(Mandatory)]
        [object]$Rows,

        # 0-based columns that can carry text that came from the scanned network (host names, titles, scan results).
        # Only these are checked, to keep large files fast.
        [int[]]$SanitizeColumns = @()
    )

    if ($null -eq $Rows) {
        return
    }

    if ($Rows.Count -eq 0) {
        return
    }

    $maxColumns = 0

    foreach ($row in $Rows) {
        if ($null -ne $row -and $row.Count -gt $maxColumns) {
            $maxColumns = $row.Count
        }
    }

    if ($maxColumns -eq 0) {
        return
    }

    $chunkSize = 5000
    $startRow = 1
    $topLeft = $null
    $bottomRight = $null
    $targetRange = $null

    $sanitizeFlags = New-Object 'bool[]' $maxColumns

    foreach ($sanitizeColumn in $SanitizeColumns) {
        if ($sanitizeColumn -ge 0 -and $sanitizeColumn -lt $maxColumns) {
            $sanitizeFlags[$sanitizeColumn] = $true
        }
    }

    $maxLength = $Script:ExcelMaxCellLength
    $truncationSuffix = " ...(truncated)"

    try {
        while ($startRow -le $Rows.Count) {
            $calculatedEndRow = $startRow + $chunkSize - 1

            if ($calculatedEndRow -gt $Rows.Count) {
                $endRow = $Rows.Count
            }
            else {
                $endRow = $calculatedEndRow
            }

            $rowCount = $endRow - $startRow + 1
            $data = New-Object 'object[,]' $rowCount, $maxColumns

            for ($r = 0; $r -lt $rowCount; $r++) {
                $sourceRow = $Rows[$startRow + $r - 1]

                for ($c = 0; $c -lt $maxColumns; $c++) {
                    if ($null -ne $sourceRow -and $c -lt $sourceRow.Count) {
                        $value = $sourceRow[$c]

                        if ($sanitizeFlags[$c] -and $value -is [string] -and $value.Length -gt 0) {
                            if ($value.Length -gt $maxLength) {
                                $value = $value.Substring(0, $maxLength - $truncationSuffix.Length) + $truncationSuffix
                                $Script:CellsTruncatedCount++
                            }

                            $first = $value[0]
                            $needsPrefix = ($first -eq [char]'=') -or ($first -eq [char]'@')

                            if (-not $needsPrefix -and ($first -eq [char]'+' -or $first -eq [char]'-')) {
                                $second = [char]0

                                if ($value.Length -gt 1) {
                                    $second = $value[1]
                                }

                                $needsPrefix = -not ([char]::IsDigit($second) -or $second -eq [char]'.')
                            }

                            if ($needsPrefix) {
                                # A leading apostrophe makes Excel keep the text as it is (it is not stored in the cell).
                                $value = "'" + $value
                                $Script:CellsEscapedCount++
                            }
                        }

                        $data[$r, $c] = $value
                    }
                    else {
                        $data[$r, $c] = $null
                    }
                }
            }

            $topLeft = $Worksheet.Cells.Item($startRow, 1)
            $bottomRight = $Worksheet.Cells.Item($endRow, $maxColumns)
            $targetRange = $Worksheet.Range($topLeft, $bottomRight)

            $targetRange.Value2 = $data

            Release-ComObject $targetRange
            Release-ComObject $topLeft
            Release-ComObject $bottomRight

            $targetRange = $null
            $topLeft = $null
            $bottomRight = $null

            $startRow = $endRow + 1
        }
    }
    finally {
        Release-ComObject $targetRange
        Release-ComObject $topLeft
        Release-ComObject $bottomRight
    }
}

function Write-HelperRowsToWorksheet {
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [Parameter(Mandatory)]
        [object]$Rows,

        [Parameter(Mandatory)]
        [int]$StartRow,

        [Parameter(Mandatory)]
        [int]$StartColumn
    )

    if ($null -eq $Rows -or $Rows.Count -eq 0) {
        return
    }

    $maxColumns = 0

    foreach ($row in $Rows) {
        if ($null -ne $row -and $row.Count -gt $maxColumns) {
            $maxColumns = $row.Count
        }
    }

    if ($maxColumns -eq 0) {
        return
    }

    $topLeft = $null
    $bottomRight = $null
    $targetRange = $null

    try {
        $rowCount = $Rows.Count
        $data = New-Object 'object[,]' $rowCount, $maxColumns

        for ($r = 0; $r -lt $rowCount; $r++) {
            for ($c = 0; $c -lt $maxColumns; $c++) {
                if ($c -lt $Rows[$r].Count) {
                    $data[$r, $c] = $Rows[$r][$c]
                }
                else {
                    $data[$r, $c] = $null
                }
            }
        }

        $topLeft = $Worksheet.Cells.Item($StartRow, $StartColumn)
        $bottomRight = $Worksheet.Cells.Item($StartRow + $rowCount - 1, $StartColumn + $maxColumns - 1)
        $targetRange = $Worksheet.Range($topLeft, $bottomRight)
        $targetRange.Value2 = $data
    }
    finally {
        Release-ComObject $targetRange
        Release-ComObject $topLeft
        Release-ComObject $bottomRight
    }
}

function Format-Worksheet {
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet
    )

    $usedRange = $null
    $headerStart = $null
    $headerEnd = $null
    $headerRange = $null

    try {
        $usedRange = $Worksheet.UsedRange

        if ($usedRange.Rows.Count -ge 1 -and $usedRange.Columns.Count -ge 1) {
            $headerStart = $Worksheet.Cells.Item(1, 1)
            $headerEnd = $Worksheet.Cells.Item(1, $usedRange.Columns.Count)
            $headerRange = $Worksheet.Range($headerStart, $headerEnd)

            $headerRange.Font.Bold = $true
            $headerRange.Interior.ColorIndex = 15

            # No wrapped text. Every row is 15 points high; with wrapping, a value that is wider than its column (such as
            # 192.168.120.254) is split over two lines and only the last line ("20.254") is visible in the 15-point row.
            $usedRange.WrapText = $false

            if (-not $Worksheet.AutoFilterMode) {
                [void]$usedRange.AutoFilter()
            }

            [void]$Worksheet.Activate()
            $Worksheet.Application.ActiveWindow.SplitRow = 1
            $Worksheet.Application.ActiveWindow.FreezePanes = $true
        }

        $Worksheet.Rows.RowHeight = 15
    }
    finally {
        Release-ComObject $headerRange
        Release-ComObject $headerStart
        Release-ComObject $headerEnd
        Release-ComObject $usedRange
    }
}

function Set-WorksheetColumnWidthsToFit {
    <#
        Fits every column of a worksheet to its content, so no value looks cut off.
        Excel's AutoFit measures the data; then 3 characters are added (the filter button covers the end of the header),
        and a column is never wider than -MaxWidth characters. A long free-text column (such as Results) therefore shows
        the beginning of its text; the full text is still in the cell.
    #>
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [double]$MaxWidth = 100,

        [double]$ExtraWidth = 3
    )

    $usedRange = $null
    $usedColumns = $null

    try {
        $usedRange = $Worksheet.UsedRange
        $columnCount = [int]$usedRange.Columns.Count

        if ($columnCount -lt 1) {
            return
        }

        $usedColumns = $usedRange.EntireColumn
        [void]$usedColumns.AutoFit()

        for ($columnNumber = 1; $columnNumber -le $columnCount; $columnNumber++) {
            $column = $null

            try {
                $column = $Worksheet.Columns.Item($columnNumber)
                $width = [double]$column.ColumnWidth + $ExtraWidth

                if ($width -gt $MaxWidth) {
                    $width = $MaxWidth
                }

                $column.ColumnWidth = $width
            }
            finally {
                Release-ComObject $column
            }
        }
    }
    finally {
        Release-ComObject $usedColumns
        Release-ComObject $usedRange
    }
}

function Set-RowBlockFontColor {
    # Colors the text of whole rows (columns 1 through LastColumn) in a block. Colors are Excel (BGR) numbers.
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [Parameter(Mandatory)]
        [int]$FirstRow,

        [Parameter(Mandatory)]
        [int]$LastRow,

        [Parameter(Mandatory)]
        [int]$LastColumn,

        [Parameter(Mandatory)]
        [int]$Color
    )

    if ($LastRow -lt $FirstRow -or $LastColumn -lt 1) {
        return
    }

    $startCell = $null
    $endCell = $null
    $range = $null

    try {
        $startCell = $Worksheet.Cells.Item($FirstRow, 1)
        $endCell = $Worksheet.Cells.Item($LastRow, $LastColumn)
        $range = $Worksheet.Range($startCell, $endCell)
        $range.Font.Color = $Color
    }
    finally {
        Release-ComObject $range
        Release-ComObject $endCell
        Release-ComObject $startCell
    }
}

function Format-ComparisonWorksheetColumns {
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet
    )

    $autoFitRange = $null
    $columnD = $null
    $columnH = $null

    try {
        # Auto adjust columns A, B, C, E, F, G, and I.
        $autoFitRange = $Worksheet.Range("A:C,E:G,I:I")
        [void]$autoFitRange.EntireColumn.AutoFit()

        # Set fixed widths for longer-text columns.
        $columnD = $Worksheet.Columns.Item(4)
        $columnD.ColumnWidth = 50

        $columnH = $Worksheet.Columns.Item(8)
        $columnH.ColumnWidth = 100

        # Preserve the requested row height after any formatting changes.
        $Worksheet.Rows.RowHeight = 15
    }
    finally {
        Release-ComObject $columnH
        Release-ComObject $columnD
        Release-ComObject $autoFitRange
    }
}

function Add-CsvToWorkbook {
    param(
        [Parameter(Mandatory)]
        [object]$Workbook,

        [Parameter(Mandatory)]
        [System.IO.FileInfo]$CsvFile,

        [Parameter(Mandatory)]
        [string]$WorksheetName,

        [Parameter(Mandatory)]
        [object]$Data
    )

    Write-Host "Importing CSV into worksheet '$WorksheetName': $($CsvFile.FullName)" -ForegroundColor Cyan

    $worksheet = $Workbook.Worksheets.Add()
    $worksheet.Name = $WorksheetName

    # The CSV was already read and checked before Excel was started.
    $rows = $Data.Rows

    if ($rows.Count -eq 0) {
        $worksheet.Cells.Item(1, 1).Value2 = "CSV file contained no importable rows."
        $worksheet.Rows.RowHeight = 15

        return [pscustomobject]@{
            Worksheet = $worksheet
            Rows      = $rows
        }
    }

    # Columns that can carry text from the scanned network: DNS, NetBIOS, OS, Title, FQDN, and CVE ID through Category (Results and so on).
    Write-RowsToWorksheet -Worksheet $worksheet -Rows $rows -SanitizeColumns (@(1, 2, 3, 6, 11) + (13..24))
    Format-Worksheet -Worksheet $worksheet

    # Fit each column to its content (up to 100 characters wide), so values such as IP addresses are fully visible.
    Set-WorksheetColumnWidthsToFit -Worksheet $worksheet

    return [pscustomobject]@{
        Worksheet = $worksheet
        Rows      = $rows
    }
}

function Test-IgRow {
    param(
        [Parameter(Mandatory)]
        [object]$Row
    )

    $type = Get-NormalizedType -TypeValue (Get-RowValue -Row $Row -Index 7)

    return $type.Equals("Ig", [System.StringComparison]::OrdinalIgnoreCase)
}

function Get-ComparisonData {
    <#
        Works out, in one pass over each file, which rows are
          - only in the current month   (new:       shown in red on the Changes sheet)
          - only in the prior month     (resolved:  shown in green on the Changes sheet)
          - in both months              (unchanged: listed on the Unchanged sheet)
        Two rows are "the same" when they have the same IP, QID, Type, Severity, and Port.
        Ig rows are left out of all three lists. The per-Type counts of Vuln and Practice rows are kept for the charts.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$CurrentWorksheetName,

        [Parameter(Mandatory)]
        [object]$CurrentRows,

        [Parameter(Mandatory)]
        [string]$PreviousWorksheetName,

        [Parameter(Mandatory)]
        [object]$PreviousRows,

        # Keys and key sets that were built when the files were read. They are rebuilt here only when not supplied.
        [AllowNull()]
        [string[]]$CurrentKeys = $null,

        [AllowNull()]
        [string[]]$PreviousKeys = $null,

        [AllowNull()]
        [object]$CurrentKeySet = $null,

        [AllowNull()]
        [object]$PreviousKeySet = $null
    )

    # Row 0 is the CSV header; rows 1 through Count - 1 are data rows.
    # Footer rows were already removed when the CSV was read, so every row here is compared.
    if ($null -eq $CurrentKeys) {
        $CurrentKeys = Get-RowKeys -Rows $CurrentRows
    }

    if ($null -eq $PreviousKeys) {
        $PreviousKeys = Get-RowKeys -Rows $PreviousRows
    }

    if ($null -eq $CurrentKeySet) {
        $CurrentKeySet = New-Object 'System.Collections.Generic.HashSet[string]'

        for ($i = 1; $i -lt $CurrentKeys.Length; $i++) {
            [void]$CurrentKeySet.Add($CurrentKeys[$i])
        }
    }

    if ($null -eq $PreviousKeySet) {
        $PreviousKeySet = New-Object 'System.Collections.Generic.HashSet[string]'

        for ($i = 1; $i -lt $PreviousKeys.Length; $i++) {
            [void]$PreviousKeySet.Add($PreviousKeys[$i])
        }
    }

    $headerRow = $null

    if ($CurrentRows.Count -gt 0) {
        $headerRow = $CurrentRows[0]
    }
    elseif ($PreviousRows.Count -gt 0) {
        $headerRow = $PreviousRows[0]
    }

    $changeRows = New-Object System.Collections.Generic.List[object]
    [void]$changeRows.Add((Get-ComparisonHeader -HeaderRow $headerRow))

    $unchangedHeader = Get-ComparisonHeader -HeaderRow $headerRow
    $unchangedHeader[0] = "In Both Worksheets"
    $unchangedRows = New-Object System.Collections.Generic.List[object]
    [void]$unchangedRows.Add($unchangedHeader)

    # Counts of Vuln and Practice rows by status, for the charts: "New|Vuln", "Unchanged|Practice", "Resolved|Vuln", ...
    $counts = @{}

    foreach ($statusName in @("New", "Unchanged", "Resolved")) {
        foreach ($typeName in @("Vuln", "Practice")) {
            $counts[($statusName + "|" + $typeName)] = 0
        }
    }

    $bothLabel = "{0} + {1}" -f $CurrentWorksheetName, $PreviousWorksheetName
    $onlyInCurrent = 0
    $onlyInPrevious = 0
    $inBoth = 0
    $igExcluded = 0

    # Ig rows are left out here, in memory, so the sheets never have to delete rows in Excel.
    for ($i = 1; $i -lt $CurrentRows.Count; $i++) {
        $row = $CurrentRows[$i]

        $typeText = ""

        if ($row.Length -gt 7 -and $null -ne $row[7]) {
            $typeText = ([string]$row[7]).Trim()
        }

        $inPrevious = $PreviousKeySet.Contains($CurrentKeys[$i])

        if ($typeText -ieq "Ig") {
            if (-not $inPrevious) {
                $igExcluded++
            }

            continue
        }

        $status = "New"

        if ($inPrevious) {
            $status = "Unchanged"
            $inBoth++
            [void]$unchangedRows.Add((Get-OutputRowFromCsvRow -WorksheetName $bothLabel -Row $row))
        }
        else {
            $onlyInCurrent++
            [void]$changeRows.Add((Get-OutputRowFromCsvRow -WorksheetName $CurrentWorksheetName -Row $row))
        }

        if ($typeText -ieq "Vuln") {
            $counts[($status + "|Vuln")]++
        }
        elseif ($typeText -ieq "Practice") {
            $counts[($status + "|Practice")]++
        }
    }

    for ($i = 1; $i -lt $PreviousRows.Count; $i++) {
        $row = $PreviousRows[$i]

        if ($CurrentKeySet.Contains($PreviousKeys[$i])) {
            continue
        }

        $typeText = ""

        if ($row.Length -gt 7 -and $null -ne $row[7]) {
            $typeText = ([string]$row[7]).Trim()
        }

        if ($typeText -ieq "Ig") {
            $igExcluded++
            continue
        }

        $onlyInPrevious++
        [void]$changeRows.Add((Get-OutputRowFromCsvRow -WorksheetName $PreviousWorksheetName -Row $row))

        if ($typeText -ieq "Vuln") {
            $counts["Resolved|Vuln"]++
        }
        elseif ($typeText -ieq "Practice") {
            $counts["Resolved|Practice"]++
        }
    }

    Write-Host ("Comparison: {0} row(s) only in '{1}' (new), {2} row(s) only in '{3}' (resolved), {4} row(s) in both months, {5} Ig row(s) excluded." -f $onlyInCurrent, $CurrentWorksheetName, $onlyInPrevious, $PreviousWorksheetName, $inBoth, $igExcluded) -ForegroundColor Gray

    return [pscustomobject]@{
        ChangeRows     = $changeRows
        UnchangedRows  = $unchangedRows
        OnlyInCurrent  = $onlyInCurrent
        OnlyInPrevious = $onlyInPrevious
        InBoth         = $inBoth
        IgExcluded     = $igExcluded
        Counts         = $counts
    }
}

function Add-ChangesWorksheet {
    <#
        The Changes worksheet: rows that are not in both months. Rows that are only in the current month are red, rows that are
        only in the prior month are green. (This worksheet was called Comparison.)
    #>
    param(
        [Parameter(Mandatory)]
        [object]$Workbook,

        [Parameter(Mandatory)]
        [object]$ComparisonData,

        [Parameter(Mandatory)]
        [string[]]$ExistingSheetNames
    )

    Write-Host "Creating the Changes worksheet..." -ForegroundColor Cyan

    $sheetName = Get-SafeWorksheetName -Name $Script:ChangesSheetName -ExistingNames $ExistingSheetNames
    $worksheet = $Workbook.Worksheets.Add()
    $worksheet.Name = $sheetName

    $outputRows = $ComparisonData.ChangeRows

    if ($outputRows.Count -gt 1048576) {
        throw ("The Changes worksheet would need {0:N0} rows, but an Excel worksheet holds at most 1,048,576. The two files are too different to compare in one workbook." -f $outputRows.Count)
    }

    if ($outputRows.Count -eq 1) {
        $noDifferencesText = "No differences found"

        if ($ComparisonData.IgExcluded -gt 0) {
            $noDifferencesText = "No differences found (excluding Ig rows)"
        }

        [void]$outputRows.Add(@($noDifferencesText, $null, $null, $null, $null, $null, $null, $null, $null))
    }

    # Column A holds the worksheet name, which is now a date such as 20261002. Format the column as text first,
    # so Excel keeps the name exactly as written instead of turning it into a number.
    $worksheetNameColumn = $null

    try {
        $worksheetNameColumn = $worksheet.Columns.Item(1)
        $worksheetNameColumn.NumberFormat = "@"
    }
    finally {
        Release-ComObject $worksheetNameColumn
    }

    # Title (column D) and Threat (column H) can hold long text.
    Write-RowsToWorksheet -Worksheet $worksheet -Rows $outputRows -SanitizeColumns @(3, 7)

    Format-Worksheet -Worksheet $worksheet
    Format-ComparisonWorksheetColumns -Worksheet $worksheet

    # The rows are written as two blocks: first the rows that are only in the current month, then the rows that are only in the prior month.
    $columnCount = @($outputRows[0]).Count
    $redColor = 255
    $greenColor = 5287936

    if ($ComparisonData.OnlyInCurrent -gt 0) {
        Set-RowBlockFontColor `
            -Worksheet $worksheet `
            -FirstRow 2 `
            -LastRow (1 + $ComparisonData.OnlyInCurrent) `
            -LastColumn $columnCount `
            -Color $redColor
    }

    if ($ComparisonData.OnlyInPrevious -gt 0) {
        Set-RowBlockFontColor `
            -Worksheet $worksheet `
            -FirstRow (2 + $ComparisonData.OnlyInCurrent) `
            -LastRow (1 + $ComparisonData.OnlyInCurrent + $ComparisonData.OnlyInPrevious) `
            -LastColumn $columnCount `
            -Color $greenColor
    }

    return ,$worksheet
}

function Add-UnchangedWorksheet {
    <#
        The Unchanged worksheet: rows that are in both months (same IP, QID, Type, Severity, and Port). Each row is listed once,
        as it appears in the current month. Ig rows are left out, as on the Changes worksheet.
    #>
    param(
        [Parameter(Mandatory)]
        [object]$Workbook,

        [Parameter(Mandatory)]
        [object]$ComparisonData,

        [Parameter(Mandatory)]
        [string[]]$ExistingSheetNames
    )

    Write-Host "Creating the Unchanged worksheet..." -ForegroundColor Cyan

    $sheetName = Get-SafeWorksheetName -Name $Script:UnchangedSheetName -ExistingNames $ExistingSheetNames
    $worksheet = $Workbook.Worksheets.Add()
    $worksheet.Name = $sheetName

    $outputRows = $ComparisonData.UnchangedRows

    if ($outputRows.Count -gt 1048576) {
        throw ("The Unchanged worksheet would need {0:N0} rows, but an Excel worksheet holds at most 1,048,576." -f $outputRows.Count)
    }

    if ($outputRows.Count -eq 1) {
        [void]$outputRows.Add(@("No items were found in both months (excluding Ig rows)", $null, $null, $null, $null, $null, $null, $null, $null))
    }

    $firstColumn = $null

    try {
        $firstColumn = $worksheet.Columns.Item(1)
        $firstColumn.NumberFormat = "@"
    }
    finally {
        Release-ComObject $firstColumn
    }

    # Title (column D) and Threat (column H) can hold long text.
    Write-RowsToWorksheet -Worksheet $worksheet -Rows $outputRows -SanitizeColumns @(3, 7)

    Format-Worksheet -Worksheet $worksheet
    Format-ComparisonWorksheetColumns -Worksheet $worksheet

    return ,$worksheet
}

# The Vuln and Practice rows of a file are needed by six steps. They are worked out once per file and kept here.
$Script:VulnPracticeCache = @{}

function Get-VulnPracticeRows {
    param(
        [Parameter(Mandatory)]
        [object]$Rows
    )

    # The list itself (not a PowerShell wrapper around it) identifies the file.
    $baseRows = $Rows.PSObject.BaseObject
    $cacheId = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($baseRows)

    if ($Script:VulnPracticeCache.ContainsKey($cacheId)) {
        $cached = $Script:VulnPracticeCache[$cacheId]

        if ([object]::ReferenceEquals($cached.Source, $baseRows) -and $cached.RowCount -eq $baseRows.Count) {
            return ,$cached.Result
        }
    }

    $filtered = New-Object System.Collections.Generic.List[object]

    for ($i = 1; $i -lt $Rows.Count; $i++) {
        $row = $Rows[$i]
        $type = Get-NormalizedType -TypeValue (Get-RowValue -Row $row -Index 7)

        if ($type.Equals("Vuln", [System.StringComparison]::OrdinalIgnoreCase) -or
            $type.Equals("Practice", [System.StringComparison]::OrdinalIgnoreCase)) {
            [void]$filtered.Add($row)
        }
    }

    $Script:VulnPracticeCache[$cacheId] = [pscustomobject]@{ Source = $baseRows; RowCount = $baseRows.Count; Result = $filtered }

    return ,$filtered
}

function Get-VulnPracticeIndex {
    # Groups the Vuln and Practice rows by IP and by QID, so each detail table reads only its own rows.
    param(
        [Parameter(Mandatory)]
        [object]$Rows
    )

    $byIp = @{}
    $byQid = @{}

    foreach ($row in (Get-VulnPracticeRows -Rows $Rows)) {
        $ip = [string](Get-RowValue -Row $row -Index 0)
        $qid = [string](Get-RowValue -Row $row -Index 5)

        if (-not (Test-BlankText -Text $ip)) {
            if (-not $byIp.ContainsKey($ip)) {
                $byIp[$ip] = New-Object System.Collections.Generic.List[object]
            }

            [void]$byIp[$ip].Add($row)
        }

        if (-not (Test-BlankText -Text $qid)) {
            if (-not $byQid.ContainsKey($qid)) {
                $byQid[$qid] = New-Object System.Collections.Generic.List[object]
            }

            [void]$byQid[$qid].Add($row)
        }
    }

    return [pscustomobject]@{
        ByIp  = $byIp
        ByQid = $byQid
    }
}

function Get-PositionChange {
    param(
        [Parameter(Mandatory)]
        [string]$Key,

        [Parameter(Mandatory)]
        [int]$CurrentPosition,

        [Parameter(Mandatory)]
        [hashtable]$PreviousPositionMap
    )

    if (-not $PreviousPositionMap.ContainsKey($Key)) {
        return "new"
    }

    $priorPosition = [int]$PreviousPositionMap[$Key]
    $change = $priorPosition - $CurrentPosition

    if ($change -eq 0) {
        return "-"
    }

    if ($change -gt 0) {
        return ("+{0}" -f $change)
    }

    return ("{0}" -f $change)
}

function Get-CountChangeText {
    # The change of a count compared with the prior month: "+3", "-2", "-" (unchanged), or "new" (not in the prior month at all).
    param(
        [Parameter(Mandatory)]
        [int]$CurrentCount,

        [Parameter(Mandatory)]
        [hashtable]$PreviousCounts,

        [Parameter(Mandatory)]
        [string]$Key
    )

    if (-not $PreviousCounts.ContainsKey($Key)) {
        return "new"
    }

    $difference = $CurrentCount - [int]$PreviousCounts[$Key]

    if ($difference -eq 0) {
        return "-"
    }

    if ($difference -gt 0) {
        return ("+{0}" -f $difference)
    }

    return ("{0}" -f $difference)
}

function Set-ValueWithChangeCell {
    <#
        Writes "value (change)" as text, for example "17 (+3)" or "1 (new)", and colors the change like the Type Severity worksheet:
        +N in red (more, or moved up), -N in green (fewer, or moved down), and bold for "-" (unchanged) and "new".
    #>
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [Parameter(Mandatory)]
        [int]$Row,

        [Parameter(Mandatory)]
        [int]$Column,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ValueText,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ChangeText
    )

    $cell = $null
    $characters = $null

    try {
        $cell = $Worksheet.Cells.Item($Row, $Column)
        $cell.NumberFormat = "@"
        $cell.Value2 = ("{0} ({1})" -f $ValueText, $ChangeText)
        $cell.Font.Bold = $false
        $cell.Font.ColorIndex = -4105

        if ($ChangeText.Length -gt 0) {
            # The change starts after "value (": the length of the value plus 2 characters, so at character length + 3.
            $characters = $cell.Characters(($ValueText.Length + 3), $ChangeText.Length)

            if ($ChangeText.StartsWith("+", [System.StringComparison]::Ordinal)) {
                # Red: more findings, or moved up the list.
                $characters.Font.Color = 255
            }
            elseif ($ChangeText.StartsWith("-", [System.StringComparison]::Ordinal) -and $ChangeText -ne "-") {
                # Green: fewer findings, or moved down the list.
                $characters.Font.Color = 5287936
            }
            else {
                $characters.Font.Bold = $true
                $characters.Font.ColorIndex = -4105
            }
        }
    }
    finally {
        Release-ComObject $characters
        Release-ComObject $cell
    }
}

function Get-TopIpStats {
    param(
        [Parameter(Mandatory)]
        [object]$CurrentRows,

        [Parameter(Mandatory)]
        [object]$PreviousRows
    )

    $currentCounts = @{}
    $previousCounts = @{}

    foreach ($row in (Get-VulnPracticeRows -Rows $CurrentRows)) {
        $ip = Get-RowValue -Row $row -Index 0

        if (-not (Test-BlankText -Text $ip)) {
            if (-not $currentCounts.ContainsKey($ip)) {
                $currentCounts[$ip] = 0
            }

            $currentCounts[$ip]++
        }
    }

    foreach ($row in (Get-VulnPracticeRows -Rows $PreviousRows)) {
        $ip = Get-RowValue -Row $row -Index 0

        if (-not (Test-BlankText -Text $ip)) {
            if (-not $previousCounts.ContainsKey($ip)) {
                $previousCounts[$ip] = 0
            }

            $previousCounts[$ip]++
        }
    }

    $previousRankedAll = @(
        $previousCounts.GetEnumerator() |
            Sort-Object `
                @{ Expression = { $_.Value }; Descending = $true },
                @{ Expression = { [string]$_.Key }; Ascending = $true }
    )

    $previousPositionMap = @{}
    $previousRankLimit = 25

    if ($previousRankedAll.Count -lt $previousRankLimit) {
        $previousRankLimit = $previousRankedAll.Count
    }

    for ($i = 0; $i -lt $previousRankLimit; $i++) {
        $previousPositionMap[[string]$previousRankedAll[$i].Key] = $i + 1
    }

    $currentRanked = @(
        $currentCounts.GetEnumerator() |
            Sort-Object `
                @{ Expression = { $_.Value }; Descending = $true },
                @{ Expression = { [string]$_.Key }; Ascending = $true } |
            Select-Object -First 25
    )

    $statsRows = New-Object System.Collections.Generic.List[object]

    for ($i = 0; $i -lt $currentRanked.Count; $i++) {
        $ip = [string]$currentRanked[$i].Key
        $position = $i + 1
        $change = Get-PositionChange -Key $ip -CurrentPosition $position -PreviousPositionMap $previousPositionMap
        $count = [int]$currentRanked[$i].Value
        $countChange = Get-CountChangeText -CurrentCount $count -PreviousCounts $previousCounts -Key $ip

        # ip, count, position, position change, count change
        [void]$statsRows.Add(@(
            $ip,
            $count,
            $position,
            $change,
            $countChange
        ))
    }

    return ,$statsRows
}

function Get-TopQidStats {
    param(
        [Parameter(Mandatory)]
        [object]$CurrentRows,

        [Parameter(Mandatory)]
        [object]$PreviousRows
    )

    $currentIpSets = @{}
    $previousIpSets = @{}
    $titleMap = @{}

    foreach ($row in (Get-VulnPracticeRows -Rows $CurrentRows)) {
        $ip = Get-RowValue -Row $row -Index 0
        $qid = Get-RowValue -Row $row -Index 5
        $title = Get-RowValue -Row $row -Index 6

        if (-not (Test-BlankText -Text $qid)) {
            if (-not $currentIpSets.ContainsKey($qid)) {
                $currentIpSets[$qid] = New-Object 'System.Collections.Generic.HashSet[string]'
            }

            if (-not (Test-BlankText -Text $ip)) {
                [void]$currentIpSets[$qid].Add($ip)
            }

            if (-not $titleMap.ContainsKey($qid) -and -not (Test-BlankText -Text $title)) {
                $titleMap[$qid] = $title
            }
        }
    }

    foreach ($row in (Get-VulnPracticeRows -Rows $PreviousRows)) {
        $ip = Get-RowValue -Row $row -Index 0
        $qid = Get-RowValue -Row $row -Index 5

        if (-not (Test-BlankText -Text $qid)) {
            if (-not $previousIpSets.ContainsKey($qid)) {
                $previousIpSets[$qid] = New-Object 'System.Collections.Generic.HashSet[string]'
            }

            if (-not (Test-BlankText -Text $ip)) {
                [void]$previousIpSets[$qid].Add($ip)
            }
        }
    }

    # Number of hosts per QID in the prior month (every QID, not only the top 25), to show how each count changed.
    $previousHostCounts = @{}

    foreach ($qid in $previousIpSets.Keys) {
        $previousHostCounts[[string]$qid] = [int]$previousIpSets[$qid].Count
    }

    $previousRankItems = foreach ($qid in $previousIpSets.Keys) {
        [pscustomobject]@{
            QID   = [string]$qid
            Count = [int]$previousIpSets[$qid].Count
        }
    }

    $previousRankedAll = @(
        $previousRankItems |
            Sort-Object `
                @{ Expression = { $_.Count }; Descending = $true },
                @{ Expression = { [string]$_.QID }; Ascending = $true }
    )

    $previousPositionMap = @{}
    $previousRankLimit = 25

    if ($previousRankedAll.Count -lt $previousRankLimit) {
        $previousRankLimit = $previousRankedAll.Count
    }

    for ($i = 0; $i -lt $previousRankLimit; $i++) {
        $previousPositionMap[[string]$previousRankedAll[$i].QID] = $i + 1
    }

    $currentRankItems = foreach ($qid in $currentIpSets.Keys) {
        [pscustomobject]@{
            QID   = [string]$qid
            Count = [int]$currentIpSets[$qid].Count
        }
    }

    $currentRanked = @(
        $currentRankItems |
            Sort-Object `
                @{ Expression = { $_.Count }; Descending = $true },
                @{ Expression = { [string]$_.QID }; Ascending = $true } |
            Select-Object -First 25
    )

    $statsRows = New-Object System.Collections.Generic.List[object]

    for ($i = 0; $i -lt $currentRanked.Count; $i++) {
        $qid = [string]$currentRanked[$i].QID
        $position = $i + 1
        $change = Get-PositionChange -Key $qid -CurrentPosition $position -PreviousPositionMap $previousPositionMap
        $title = ""

        if ($titleMap.ContainsKey($qid)) {
            $title = [string]$titleMap[$qid]
        }

        $hostCount = [int]$currentRanked[$i].Count
        $hostCountChange = Get-CountChangeText -CurrentCount $hostCount -PreviousCounts $previousHostCounts -Key $qid

        # qid, title, total hosts, position, position change, total hosts change
        [void]$statsRows.Add(@(
            $qid,
            $title,
            $hostCount,
            $position,
            $change,
            $hostCountChange
        ))
    }

    return ,$statsRows
}

function Set-PositionChangeCellFormatting {
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [Parameter(Mandatory)]
        [int]$WorksheetRow,

        [Parameter(Mandatory)]
        [int]$ChangeColumn,

        [AllowNull()]
        [object]$ChangeValue
    )

    $cell = $null

    try {
        $cell = $Worksheet.Cells.Item($WorksheetRow, $ChangeColumn)
        $cell.NumberFormat = "@"

        $displayValue = [string]$ChangeValue

        if (Test-BlankText -Text $displayValue) {
            $displayValue = "-"
        }

        $cell.Value2 = $displayValue
        $cell.Font.Bold = $false

        if ($displayValue.StartsWith("+")) {
            # Red for improved/moved-up position.
            $cell.Font.Color = 255
        }
        elseif ($displayValue.StartsWith("-") -and $displayValue -ne "-") {
            # Green for decreased/moved-down position.
            $cell.Font.Color = 5287936
        }
        else {
            $cell.Font.ColorIndex = -4105
        }

        if ($displayValue -eq "new" -or $displayValue -eq "-") {
            $cell.Font.Bold = $true
        }
    }
    finally {
        Release-ComObject $cell
    }
}

function Apply-ChangeFormattingFromRows {
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [Parameter(Mandatory)]
        [object]$SourceRows,

        [Parameter(Mandatory)]
        [int]$WorksheetStartRow,

        [Parameter(Mandatory)]
        [int]$ChangeColumn,

        [Parameter(Mandatory)]
        [int]$SourceChangeIndex
    )

    for ($i = 0; $i -lt $SourceRows.Count; $i++) {
        $worksheetRow = $WorksheetStartRow + $i

        Set-PositionChangeCellFormatting `
            -Worksheet $Worksheet `
            -WorksheetRow $worksheetRow `
            -ChangeColumn $ChangeColumn `
            -ChangeValue $SourceRows[$i][$SourceChangeIndex]
    }
}

function Get-TopIpChartStats {
    param(
        [Parameter(Mandatory)]
        [object]$CurrentRows
    )

    $ipStats = @{}

    foreach ($row in (Get-VulnPracticeRows -Rows $CurrentRows)) {
        $ip = Get-RowValue -Row $row -Index 0
        $type = Get-NormalizedType -TypeValue (Get-RowValue -Row $row -Index 7)

        if (Test-BlankText -Text $ip) {
            continue
        }

        if (-not $ipStats.ContainsKey($ip)) {
            $ipStats[$ip] = [pscustomobject]@{
                IP       = $ip
                Vuln     = 0
                Practice = 0
                Total    = 0
            }
        }

        if ($type.Equals("Vuln", [System.StringComparison]::OrdinalIgnoreCase)) {
            $ipStats[$ip].Vuln++
            $ipStats[$ip].Total++
        }
        elseif ($type.Equals("Practice", [System.StringComparison]::OrdinalIgnoreCase)) {
            $ipStats[$ip].Practice++
            $ipStats[$ip].Total++
        }
    }

    $ranked = @(
        $ipStats.Values |
            Sort-Object `
                @{ Expression = { $_.Total }; Descending = $true },
                @{ Expression = { [string]$_.IP }; Ascending = $true } |
            Select-Object -First 25
    )

    $rows = New-Object System.Collections.Generic.List[object]
    [void]$rows.Add(@("IP", "Vuln", "Practice", "Total"))

    foreach ($item in $ranked) {
        [void]$rows.Add(@(
            $item.IP,
            [int]$item.Vuln,
            [int]$item.Practice,
            [int]$item.Total
        ))
    }

    return ,$rows
}

function Get-TopQidChartStats {
    param(
        [Parameter(Mandatory)]
        [object]$CurrentRows
    )

    $qidStats = @{}

    foreach ($row in (Get-VulnPracticeRows -Rows $CurrentRows)) {
        $ip = Get-RowValue -Row $row -Index 0
        $qid = Get-RowValue -Row $row -Index 5
        $type = Get-NormalizedType -TypeValue (Get-RowValue -Row $row -Index 7)

        if (Test-BlankText -Text $qid) {
            continue
        }

        if (-not $qidStats.ContainsKey($qid)) {
            $qidStats[$qid] = [pscustomobject]@{
                QID         = $qid
                VulnIPs     = New-Object 'System.Collections.Generic.HashSet[string]'
                PracticeIPs = New-Object 'System.Collections.Generic.HashSet[string]'
                TotalIPs    = New-Object 'System.Collections.Generic.HashSet[string]'
            }
        }

        if (-not (Test-BlankText -Text $ip)) {
            [void]$qidStats[$qid].TotalIPs.Add($ip)

            if ($type.Equals("Vuln", [System.StringComparison]::OrdinalIgnoreCase)) {
                [void]$qidStats[$qid].VulnIPs.Add($ip)
            }
            elseif ($type.Equals("Practice", [System.StringComparison]::OrdinalIgnoreCase)) {
                [void]$qidStats[$qid].PracticeIPs.Add($ip)
            }
        }
    }

    $rankItems = foreach ($qid in $qidStats.Keys) {
        $vulnCount = [int]$qidStats[$qid].VulnIPs.Count
        $practiceCount = [int]$qidStats[$qid].PracticeIPs.Count
        $totalHostCount = [int]$qidStats[$qid].TotalIPs.Count

        [pscustomobject]@{
            QID      = [string]$qid
            Vuln     = $vulnCount
            Practice = $practiceCount
            Total    = $totalHostCount
        }
    }

    $ranked = @(
        $rankItems |
            Sort-Object `
                @{ Expression = { $_.Total }; Descending = $true },
                @{ Expression = { [string]$_.QID }; Ascending = $true } |
            Select-Object -First 25
    )

    $rows = New-Object System.Collections.Generic.List[object]
    [void]$rows.Add(@("QID", "Vuln", "Practice", "Total"))

    foreach ($item in $ranked) {
        [void]$rows.Add(@(
            $item.QID,
            [int]$item.Vuln,
            [int]$item.Practice,
            [int]$item.Total
        ))
    }

    return ,$rows
}

function Get-TopIpDetailRows {
    param(
        [Parameter(Mandatory)]
        [object]$CurrentRows,

        [Parameter(Mandatory)]
        [string]$Ip,

        # The Vuln and Practice rows of this IP, when already grouped (see Get-VulnPracticeIndex).
        [AllowNull()]
        [object]$SourceRows = $null
    )

    $detailMap = @{}

    if ($null -eq $SourceRows) {
        $SourceRows = Get-VulnPracticeRows -Rows $CurrentRows
    }

    foreach ($row in $SourceRows) {
        $rowIp = [string](Get-RowValue -Row $row -Index 0)

        if (-not $rowIp.Equals($Ip, [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }

        $qid = [string](Get-RowValue -Row $row -Index 5)
        $title = [string](Get-RowValue -Row $row -Index 6)
        $type = [string](Get-NormalizedType -TypeValue (Get-RowValue -Row $row -Index 7))

        if (Test-BlankText -Text $qid) {
            continue
        }

        $key = ($qid, $title, $type) -join [char]31

        if (-not $detailMap.ContainsKey($key)) {
            $detailMap[$key] = [pscustomobject]@{
                QID   = $qid
                Title = $title
                Type  = $type
            }
        }
    }

    $detailRows = New-Object System.Collections.Generic.List[object]

    $rankedDetails = @(
        $detailMap.Values |
            Sort-Object `
                @{ Expression = { [string]$_.QID }; Ascending = $true },
                @{ Expression = { [string]$_.Type }; Ascending = $true },
                @{ Expression = { [string]$_.Title }; Ascending = $true }
    )

    foreach ($item in $rankedDetails) {
        [void]$detailRows.Add(@(
            "",
            [string]$item.QID,
            [string]$item.Title,
            [string]$item.Type
        ))
    }

    return ,$detailRows
}

function Get-TopQidDetailRows {
    param(
        [Parameter(Mandatory)]
        [object]$CurrentRows,

        [Parameter(Mandatory)]
        [string]$Qid,

        # The Vuln and Practice rows of this QID, when already grouped (see Get-VulnPracticeIndex).
        [AllowNull()]
        [object]$SourceRows = $null
    )

    $detailMap = @{}

    if ($null -eq $SourceRows) {
        $SourceRows = Get-VulnPracticeRows -Rows $CurrentRows
    }

    foreach ($row in $SourceRows) {
        $rowQid = [string](Get-RowValue -Row $row -Index 5)

        if (-not $rowQid.Equals($Qid, [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }

        $ip = [string](Get-RowValue -Row $row -Index 0)
        $dns = [string](Get-RowValue -Row $row -Index 1)
        $type = [string](Get-NormalizedType -TypeValue (Get-RowValue -Row $row -Index 7))

        if (Test-BlankText -Text $ip) {
            continue
        }

        $key = ($ip, $dns, $type) -join [char]31

        if (-not $detailMap.ContainsKey($key)) {
            $detailMap[$key] = [pscustomobject]@{
                IP   = $ip
                DNS  = $dns
                Type = $type
            }
        }
    }

    $detailRows = New-Object System.Collections.Generic.List[object]

    $rankedDetails = @(
        $detailMap.Values |
            Sort-Object `
                @{ Expression = { [string]$_.IP }; Ascending = $true },
                @{ Expression = { [string]$_.Type }; Ascending = $true },
                @{ Expression = { [string]$_.DNS }; Ascending = $true }
    )

    foreach ($item in $rankedDetails) {
        [void]$detailRows.Add(@(
            "",
            [string]$item.IP,
            [string]$item.DNS,
            [string]$item.Type
        ))
    }

    return ,$detailRows
}

function Group-WorksheetRows {
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [Parameter(Mandatory)]
        [int]$StartRow,

        [Parameter(Mandatory)]
        [int]$EndRow
    )

    $startRowObject = $null
    $endRowObject = $null
    $groupRange = $null

    if ($EndRow -lt $StartRow) {
        return
    }

    try {
        $startRowObject = $Worksheet.Rows.Item($StartRow)
        $endRowObject = $Worksheet.Rows.Item($EndRow)
        $groupRange = $Worksheet.Range($startRowObject, $endRowObject)
        [void]$groupRange.Rows.Group()
    }
    finally {
        Release-ComObject $groupRange
        Release-ComObject $endRowObject
        Release-ComObject $startRowObject
    }
}

function Format-GroupedStatsWorksheet {
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [Parameter(Mandatory)]
        [string]$UsedRangeAddress,

        [Parameter(Mandatory)]
        [string]$TitleRangeAddress,

        [Parameter(Mandatory)]
        [string]$SummaryHeaderAddress,

        [Parameter(Mandatory)]
        [int]$PositionChangeColumn
    )

    $usedRange = $null
    $titleRange = $null
    $headerRange = $null
    $changeColumn = $null

    try {
        $usedRange = $Worksheet.Range($UsedRangeAddress)

        # Keep the grouped stats sheets compact. Headers may wrap, but detail rows stay single-line.
        $usedRange.WrapText = $false
        $usedRange.ShrinkToFit = $false
        $usedRange.VerticalAlignment = -4160

        $titleRange = $Worksheet.Range($TitleRangeAddress)
        $titleRange.Font.Bold = $true
        $titleRange.Font.Size = 12
        $titleRange.WrapText = $false

        $headerRange = $Worksheet.Range($SummaryHeaderAddress)
        $headerRange.Font.Bold = $true
        $headerRange.WrapText = $true
        $headerRange.Interior.ColorIndex = 15

        $changeColumn = $Worksheet.Columns.Item($PositionChangeColumn)
        $changeColumn.NumberFormat = "@"

        $Worksheet.Rows.RowHeight = 15
        $Worksheet.Rows.Item(2).RowHeight = 24

        [void]$Worksheet.Activate()
        $Worksheet.Application.ActiveWindow.SplitRow = 2
        $Worksheet.Application.ActiveWindow.FreezePanes = $true

        # Summary rows are above the detail rows. Outline level 1 starts with only parent rows visible.
        $Worksheet.Outline.SummaryRow = 0
        $Worksheet.Outline.ShowLevels(1)
    }
    finally {
        Release-ComObject $changeColumn
        Release-ComObject $headerRange
        Release-ComObject $titleRange
        Release-ComObject $usedRange
    }
}

function Format-DetailHeaderRows {
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [Parameter(Mandatory)]
        [object]$Groups,

        [Parameter(Mandatory)]
        [string]$ColumnRangePrefix
    )

    $headerRange = $null

    if ($null -eq $Groups -or $Groups.Count -eq 0) {
        return
    }

    $rangeParts = $ColumnRangePrefix.Split(":")

    if ($rangeParts.Count -ne 2 -or
        (Test-BlankText -Text $rangeParts[0]) -or
        (Test-BlankText -Text $rangeParts[1])) {
        throw "Invalid ColumnRangePrefix. Expected a value such as 'A:D' or 'A:E'. Actual value: $ColumnRangePrefix"
    }

    $startColumnLetter = $rangeParts[0].Trim()
    $endColumnLetter = $rangeParts[1].Trim()

    foreach ($group in $Groups) {
        try {
            # The group's StartRow is the child/detail column-header row that becomes visible when the group is expanded.
            # Build a valid row-specific address such as A10:D10 rather than A:D10.
            $headerAddress = "{0}{1}:{2}{1}" -f $startColumnLetter, $group.StartRow, $endColumnLetter
            $headerRange = $Worksheet.Range($headerAddress)
            $headerRange.Font.Bold = $true
            $headerRange.Interior.ColorIndex = 15
        }
        finally {
            Release-ComObject $headerRange
            $headerRange = $null
        }
    }

    # Preserve compact row height after applying bold header formatting.
    $Worksheet.Rows.RowHeight = 15
}

function Format-GroupedDetailColumnAlignment {
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [Parameter(Mandatory)]
        [object]$Groups,

        [Parameter(Mandatory)]
        [int]$ColumnNumber,

        [int]$HorizontalAlignment = -4131
    )

    $startCell = $null
    $endCell = $null
    $detailRange = $null

    if ($null -eq $Groups -or $Groups.Count -eq 0) {
        return
    }

    foreach ($group in $Groups) {
        try {
            # StartRow is the child/detail header row. Apply alignment to that row and all child rows.
            $startCell = $Worksheet.Cells.Item($group.StartRow, $ColumnNumber)
            $endCell = $Worksheet.Cells.Item($group.EndRow, $ColumnNumber)
            $detailRange = $Worksheet.Range($startCell, $endCell)
            $detailRange.NumberFormat = "@"
            $detailRange.HorizontalAlignment = $HorizontalAlignment
        }
        finally {
            Release-ComObject $detailRange
            Release-ComObject $endCell
            Release-ComObject $startCell
            $detailRange = $null
            $endCell = $null
            $startCell = $null
        }
    }

    # Preserve compact row height after applying alignment.
    $Worksheet.Rows.RowHeight = 15
}

function Add-StatsTablesWorksheet {
    param(
        [Parameter(Mandatory)]
        [object]$Workbook,

        [Parameter(Mandatory)]
        [object]$CurrentRows,

        [Parameter(Mandatory)]
        [object]$PreviousRows,

        [Parameter(Mandatory)]
        [string[]]$ExistingSheetNames
    )

    Write-Host "Creating split Stats tables worksheets with compact collapsed detail groups..." -ForegroundColor Cyan

    $ipSheetName = Get-SafeWorksheetName -Name "Stats - Top IPs" -ExistingNames $ExistingSheetNames
    $ipWorksheet = $Workbook.Worksheets.Add()
    $ipWorksheet.Name = $ipSheetName

    $updatedExistingNames = @($ExistingSheetNames + $ipSheetName)
    $qidSheetName = Get-SafeWorksheetName -Name "Stats - Top QIDs" -ExistingNames $updatedExistingNames
    $qidWorksheet = $Workbook.Worksheets.Add()
    $qidWorksheet.Name = $qidSheetName

    $ipStats = Get-TopIpStats -CurrentRows $CurrentRows -PreviousRows $PreviousRows
    $qidStats = Get-TopQidStats -CurrentRows $CurrentRows -PreviousRows $PreviousRows
    $currentIndex = Get-VulnPracticeIndex -Rows $CurrentRows
    $emptyRows = New-Object System.Collections.Generic.List[object]

    # -----------------------------
    # Stats - Top IPs
    # -----------------------------
    $ipRows = New-Object System.Collections.Generic.List[object]
    $ipDetailGroups = New-Object System.Collections.Generic.List[object]
    $ipSummaryRows = New-Object System.Collections.Generic.List[object]

    [void]$ipRows.Add(@("Top 25 IPs by Total QID Count - Vuln and Practice", $null, $null, $null))
    [void]$ipRows.Add(@("IP", "Total QID Count (change) / QID", "Position (change) / Title", "Type"))

    foreach ($summaryRow in $ipStats) {
        # The count and the position are written after the rows, as text with a colored change: "17 (+3)" and "1 (+1)".
        [void]$ipRows.Add(@([string]$summaryRow[0], $null, $null, $null))
        $parentRowNumber = $ipRows.Count

        [void]$ipSummaryRows.Add([pscustomobject]@{
            RowNumber      = $parentRowNumber
            CountText      = [string]$summaryRow[1]
            CountChange    = [string]$summaryRow[4]
            PositionText   = [string]$summaryRow[2]
            PositionChange = [string]$summaryRow[3]
        })

        $ipKey = [string]$summaryRow[0]
        $ipSource = $emptyRows

        if ($currentIndex.ByIp.ContainsKey($ipKey)) {
            $ipSource = $currentIndex.ByIp[$ipKey]
        }

        $detailRows = Get-TopIpDetailRows -CurrentRows $CurrentRows -Ip $ipKey -SourceRows $ipSource

        if ($detailRows.Count -gt 0) {
            $detailStartRow = $ipRows.Count + 1

            [void]$ipRows.Add(@("", "QID", "Title", "Type"))

            foreach ($detailRow in $detailRows) {
                [void]$ipRows.Add($detailRow)
            }

            $detailEndRow = $ipRows.Count

            [void]$ipDetailGroups.Add([pscustomobject]@{
                ParentRow = $parentRowNumber
                StartRow  = $detailStartRow
                EndRow    = $detailEndRow
            })
        }
    }

    if ($ipStats.Count -eq 0) {
        [void]$ipRows.Add(@("No Vuln or Practice rows were found in the current CSV.", $null, $null, $null))
    }

    # Columns B and C hold QIDs and titles; titles come from the scanned network, so they are checked.
    Write-RowsToWorksheet -Worksheet $ipWorksheet -Rows $ipRows -SanitizeColumns @(1, 2)

    foreach ($summaryInfo in $ipSummaryRows) {
        Set-ValueWithChangeCell `
            -Worksheet $ipWorksheet `
            -Row $summaryInfo.RowNumber `
            -Column 2 `
            -ValueText $summaryInfo.CountText `
            -ChangeText $summaryInfo.CountChange

        Set-ValueWithChangeCell `
            -Worksheet $ipWorksheet `
            -Row $summaryInfo.RowNumber `
            -Column 3 `
            -ValueText $summaryInfo.PositionText `
            -ChangeText $summaryInfo.PositionChange
    }

    foreach ($group in $ipDetailGroups) {
        Group-WorksheetRows -Worksheet $ipWorksheet -StartRow $group.StartRow -EndRow $group.EndRow
    }

    Format-GroupedStatsWorksheet `
        -Worksheet $ipWorksheet `
        -UsedRangeAddress ("A1:D{0}" -f $ipRows.Count) `
        -TitleRangeAddress "A1:D1" `
        -SummaryHeaderAddress "A2:D2" `
        -PositionChangeColumn 3

    Format-DetailHeaderRows `
        -Worksheet $ipWorksheet `
        -Groups $ipDetailGroups `
        -ColumnRangePrefix "A:D"

    Format-GroupedDetailColumnAlignment `
        -Worksheet $ipWorksheet `
        -Groups $ipDetailGroups `
        -ColumnNumber 2

    $ipWorksheet.Columns.Item(1).ColumnWidth = 20
    $ipWorksheet.Columns.Item(2).ColumnWidth = 32
    $ipWorksheet.Columns.Item(3).ColumnWidth = 70
    $ipWorksheet.Columns.Item(4).ColumnWidth = 22
    $ipWorksheet.Rows.RowHeight = 15
    $ipWorksheet.Outline.ShowLevels(1)

    # -----------------------------
    # Stats - Top QIDs
    # -----------------------------
    $qidRows = New-Object System.Collections.Generic.List[object]
    $qidDetailGroups = New-Object System.Collections.Generic.List[object]
    $qidSummaryRows = New-Object System.Collections.Generic.List[object]

    [void]$qidRows.Add(@("Top 25 QIDs by Total Hosts - Vuln and Practice", $null, $null, $null))
    [void]$qidRows.Add(@("QID", "Title / IP", "Total Hosts (change) / DNS", "Position (change) / Type"))

    foreach ($summaryRow in $qidStats) {
        # The number of hosts and the position are written after the rows, as text with a colored change: "12 (+3)" and "1 (+1)".
        [void]$qidRows.Add(@([string]$summaryRow[0], [string]$summaryRow[1], $null, $null))
        $parentRowNumber = $qidRows.Count

        [void]$qidSummaryRows.Add([pscustomobject]@{
            RowNumber      = $parentRowNumber
            HostsText      = [string]$summaryRow[2]
            HostsChange    = [string]$summaryRow[5]
            PositionText   = [string]$summaryRow[3]
            PositionChange = [string]$summaryRow[4]
        })

        $qidKey = [string]$summaryRow[0]
        $qidSource = $emptyRows

        if ($currentIndex.ByQid.ContainsKey($qidKey)) {
            $qidSource = $currentIndex.ByQid[$qidKey]
        }

        $detailRows = Get-TopQidDetailRows -CurrentRows $CurrentRows -Qid $qidKey -SourceRows $qidSource

        if ($detailRows.Count -gt 0) {
            $detailStartRow = $qidRows.Count + 1

            [void]$qidRows.Add(@("", "IPs", "DNS", "Type"))

            foreach ($detailRow in $detailRows) {
                [void]$qidRows.Add($detailRow)
            }

            $detailEndRow = $qidRows.Count

            [void]$qidDetailGroups.Add([pscustomobject]@{
                ParentRow = $parentRowNumber
                StartRow  = $detailStartRow
                EndRow    = $detailEndRow
            })
        }
    }

    if ($qidStats.Count -eq 0) {
        [void]$qidRows.Add(@("No Vuln or Practice rows were found in the current CSV.", $null, $null, $null))
    }

    # Column B holds titles and IPs, column C holds DNS names; both come from the scanned network, so they are checked.
    Write-RowsToWorksheet -Worksheet $qidWorksheet -Rows $qidRows -SanitizeColumns @(1, 2)

    foreach ($summaryInfo in $qidSummaryRows) {
        Set-ValueWithChangeCell `
            -Worksheet $qidWorksheet `
            -Row $summaryInfo.RowNumber `
            -Column 3 `
            -ValueText $summaryInfo.HostsText `
            -ChangeText $summaryInfo.HostsChange

        Set-ValueWithChangeCell `
            -Worksheet $qidWorksheet `
            -Row $summaryInfo.RowNumber `
            -Column 4 `
            -ValueText $summaryInfo.PositionText `
            -ChangeText $summaryInfo.PositionChange
    }

    foreach ($group in $qidDetailGroups) {
        Group-WorksheetRows -Worksheet $qidWorksheet -StartRow $group.StartRow -EndRow $group.EndRow
    }

    Format-GroupedStatsWorksheet `
        -Worksheet $qidWorksheet `
        -UsedRangeAddress ("A1:D{0}" -f $qidRows.Count) `
        -TitleRangeAddress "A1:D1" `
        -SummaryHeaderAddress "A2:D2" `
        -PositionChangeColumn 4

    Format-DetailHeaderRows `
        -Worksheet $qidWorksheet `
        -Groups $qidDetailGroups `
        -ColumnRangePrefix "A:D"

    $qidWorksheet.Columns.Item(1).ColumnWidth = 16
    $qidWorksheet.Columns.Item(2).ColumnWidth = 62
    $qidWorksheet.Columns.Item(3).ColumnWidth = 32
    $qidWorksheet.Columns.Item(4).ColumnWidth = 28
    $qidWorksheet.Rows.RowHeight = 15
    $qidWorksheet.Outline.ShowLevels(1)

    return [pscustomobject]@{
        IpWorksheet  = $ipWorksheet
        QidWorksheet = $qidWorksheet
        IpCount      = $ipStats.Count
        QidCount     = $qidStats.Count
    }
}

function Add-StackedBarChart {
    param(
        [Parameter(Mandatory)]
        [object]$ChartWorksheet,

        [Parameter(Mandatory)]
        [object]$SourceWorksheet,

        [Parameter(Mandatory)]
        [string]$Title,

        [Parameter(Mandatory)]
        [string]$CategoryRangeAddress,

        [Parameter(Mandatory)]
        [string]$VulnRangeAddress,

        [Parameter(Mandatory)]
        [string]$PracticeRangeAddress,

        [Parameter(Mandatory)]
        [string]$TotalRangeAddress,

        [Parameter(Mandatory)]
        [double]$Left,

        [Parameter(Mandatory)]
        [double]$Top,

        [int]$GridlinesAboveHighestValue = 0,

        [double]$LabelSpacerPercent = 0.18,

        [int]$MinimumLabelSpacer = 4,

        [int]$DataLabelPosition = -4108,

        [double]$DataLabelLeftMarginPoints = 14.4
    )

    $chartObject = $null
    $chart = $null
    $seriesCollection = $null
    $chartGroup = $null
    $vulnSeries = $null
    $practiceSeries = $null
    $labelSeries = $null
    $labelDataLabels = $null
    $categoryRange = $null
    $vulnRange = $null
    $practiceRange = $null
    $totalRange = $null
    $labelSpacerStart = $null
    $labelSpacerEnd = $null
    $labelTextStart = $null
    $labelTextEnd = $null
    $labelSpacerRange = $null
    $labelTextRange = $null
    $valueAxis = $null
    $categoryAxis = $null

    try {
        # Compact chart size while preserving room for 25 vertical columns and rotated labels.
        $chartObject = $ChartWorksheet.ChartObjects().Add($Left, $Top, 950, 360)
        $chart = $chartObject.Chart

        # xlColumnStacked = 52. Vertical stacked columns.
        $chart.ChartType = 52
        $chart.HasTitle = $true
        $chart.ChartTitle.Text = $Title
        $chart.HasLegend = $true

        try {
            $chart.PlotVisibleOnly = $false
        }
        catch {
            # Some Excel versions reject this depending on chart state.
        }

        $categoryRange = $SourceWorksheet.Range($CategoryRangeAddress)
        $vulnRange = $SourceWorksheet.Range($VulnRangeAddress)
        $practiceRange = $SourceWorksheet.Range($PracticeRangeAddress)
        $totalRange = $SourceWorksheet.Range($TotalRangeAddress)

        $pointCount = [int]$totalRange.Rows.Count
        $firstHelperRow = [int]$totalRange.Row
        $totalColumn = [int]$totalRange.Column
        $labelSpacerColumn = $totalColumn + 1
        $labelTextColumn = $totalColumn + 2
        $lastHelperRow = $firstHelperRow + $pointCount - 1
        $maxTotal = 0

        $labelSpacerStart = $SourceWorksheet.Cells.Item($firstHelperRow, $labelSpacerColumn)
        $labelSpacerEnd = $SourceWorksheet.Cells.Item($lastHelperRow, $labelSpacerColumn)
        $labelTextStart = $SourceWorksheet.Cells.Item($firstHelperRow, $labelTextColumn)
        $labelTextEnd = $SourceWorksheet.Cells.Item($lastHelperRow, $labelTextColumn)
        $labelSpacerRange = $SourceWorksheet.Range($labelSpacerStart, $labelSpacerEnd)
        $labelTextRange = $SourceWorksheet.Range($labelTextStart, $labelTextEnd)

        for ($pointIndex = 1; $pointIndex -le $pointCount; $pointIndex++) {
            $totalCell = $null

            try {
                $totalCell = $totalRange.Cells.Item($pointIndex, 1)

                if ($null -ne $totalCell.Value2) {
                    $totalValueForMax = [int]$totalCell.Value2

                    if ($totalValueForMax -gt $maxTotal) {
                        $maxTotal = $totalValueForMax
                    }
                }
            }
            finally {
                Release-ComObject $totalCell
            }
        }

        # Invisible label anchor height. This positions rotated labels above the visible stacked column.
        # The IP chart needs a larger spacer because IP labels are visually denser and were slightly overlapping the bars.
        $spacerValue = $MinimumLabelSpacer

        if ($maxTotal -gt 0) {
            $spacerValue = [int][Math]::Max($MinimumLabelSpacer, [Math]::Ceiling([double]$maxTotal * $LabelSpacerPercent))
        }

        for ($pointIndex = 1; $pointIndex -le $pointCount; $pointIndex++) {
            $vulnValue = 0
            $practiceValue = 0
            $totalValue = 0

            $vulnCell = $null
            $practiceCell = $null
            $totalCell = $null
            $spacerCell = $null
            $labelTextCell = $null

            try {
                $vulnCell = $vulnRange.Cells.Item($pointIndex, 1)
                $practiceCell = $practiceRange.Cells.Item($pointIndex, 1)
                $totalCell = $totalRange.Cells.Item($pointIndex, 1)
                $spacerCell = $labelSpacerRange.Cells.Item($pointIndex, 1)
                $labelTextCell = $labelTextRange.Cells.Item($pointIndex, 1)

                if ($null -ne $vulnCell.Value2) {
                    $vulnValue = [int]$vulnCell.Value2
                }

                if ($null -ne $practiceCell.Value2) {
                    $practiceValue = [int]$practiceCell.Value2
                }

                if ($null -ne $totalCell.Value2) {
                    $totalValue = [int]$totalCell.Value2
                }

                $spacerCell.Value2 = $spacerValue
                $labelTextCell.Value2 = ("V:{0}    P:{1}    T:{2}" -f $vulnValue, $practiceValue, $totalValue)
            }
            finally {
                Release-ComObject $labelTextCell
                Release-ComObject $spacerCell
                Release-ComObject $totalCell
                Release-ComObject $practiceCell
                Release-ComObject $vulnCell
            }
        }

        $seriesCollection = $chart.SeriesCollection()

        $vulnSeries = $seriesCollection.NewSeries()
        $vulnSeries.Name = "Vuln"
        $vulnSeries.XValues = $categoryRange
        $vulnSeries.Values = $vulnRange

        try {
            # Red
            $vulnSeries.Format.Fill.ForeColor.RGB = 255
        }
        catch {
            # Ignore chart color formatting failures.
        }

        $practiceSeries = $seriesCollection.NewSeries()
        $practiceSeries.Name = "Practice"
        $practiceSeries.XValues = $categoryRange
        $practiceSeries.Values = $practiceRange

        try {
            # Blue
            $practiceSeries.Format.Fill.ForeColor.RGB = 12611584
        }
        catch {
            # Ignore chart color formatting failures.
        }

        # Hidden label-anchor series. This creates an invisible segment above each column,
        # allowing each label to sit above the full stacked column instead of on the colored bar.
        $labelSeries = $seriesCollection.NewSeries()
        $labelSeries.Name = "Values"
        $labelSeries.XValues = $categoryRange
        $labelSeries.Values = $labelSpacerRange

        try {
            $labelSeries.Format.Fill.Visible = 0
            $labelSeries.Format.Line.Visible = 0
        }
        catch {
            try {
                $labelSeries.Format.Fill.Transparency = 1
                $labelSeries.Format.Line.Transparency = 1
            }
            catch {
                # Ignore hidden-series formatting failures.
            }
        }

        try {
            # Make the vertical columns thinner. Higher GapWidth increases the space between columns.
            # GapWidth 100 keeps the bars reasonably thin without making the chart require excessive space.
            # Overlap keeps the stacked series aligned.
            $chartGroup = $chart.ChartGroups(1)
            $chartGroup.GapWidth = 100
            $chartGroup.Overlap = 100
        }
        catch {
            # Ignore chart group spacing failures.
        }

        try {
            # Apply the requested position at the series data-label level first.
            # This prevents Excel from reverting individual labels to center in some chart states.
            $labelDataLabels = $labelSeries.DataLabels()
            $labelDataLabels.Position = $DataLabelPosition
        }
        catch {
            # Ignore series-level label position errors.
        }

        try {
            # xlValue = 2
            $valueAxis = $chart.Axes(2)
            $valueAxis.HasMajorGridlines = $true

            if ($maxTotal -gt 0) {
                if ($GridlinesAboveHighestValue -gt 0) {
                    # For charts that need tighter vertical scaling, force a calculated major unit and maximum scale.
                    # This makes the number of horizontal gridlines above the highest visible value predictable.
                    $majorUnit = [int][Math]::Max(1, [Math]::Ceiling([double]$maxTotal / 5.0))
                    $majorUnit = [int][Math]::Max($majorUnit, $spacerValue)
                    $highestGridIndex = [int][Math]::Floor([double]$maxTotal / [double]$majorUnit)
                    $maximumScale = [double](($highestGridIndex + $GridlinesAboveHighestValue) * $majorUnit)

                    # Safety check: keep enough room for the invisible spacer that carries the rotated label.
                    while ($maximumScale -lt ([double]$maxTotal + [double]$spacerValue)) {
                        $majorUnit++
                        $highestGridIndex = [int][Math]::Floor([double]$maxTotal / [double]$majorUnit)
                        $maximumScale = [double](($highestGridIndex + $GridlinesAboveHighestValue) * $majorUnit)
                    }

                    $valueAxis.MajorUnit = [double]$majorUnit
                    $valueAxis.MaximumScale = $maximumScale
                }
                else {
                    # Add room for invisible label spacer and rotated text above the vertical columns without making the scale too tall.
                    $valueAxis.MaximumScale = [double]([Math]::Ceiling(([double]$maxTotal + ([double]$spacerValue * 2.25)) * 1.08))
                }
            }
        }
        catch {
            # Ignore value axis formatting issues.
        }

        try {
            # xlCategory = 1. Rotate category labels for readability with 25 vertical bars.
            $categoryAxis = $chart.Axes(1)
            $categoryAxis.TickLabels.Orientation = 45
            $categoryAxis.TickLabels.Font.Size = 7
        }
        catch {
            # Ignore category axis formatting issues.
        }

        try {
            for ($pointIndex = 1; $pointIndex -le $pointCount; $pointIndex++) {
                $labelPoint = $null
                $label = $null
                $labelTextCell = $null

                try {
                    $labelTextCell = $labelTextRange.Cells.Item($pointIndex, 1)
                    $labelPoint = $labelSeries.Points($pointIndex)
                    $labelPoint.HasDataLabel = $true
                    $label = $labelPoint.DataLabel()
                    $label.Text = [string]$labelTextCell.Value2
                    $label.Font.Bold = $true
                    $label.Font.Size = 10
                    $label.Font.Color = 0

                    try {
                        # Rotate label 90 degrees. With the text ordered V, P, T, Excel displays V at the bottom and T at the top.
                        $label.Orientation = 90
                    }
                    catch {
                        # Ignore label orientation errors.
                    }

                    try {
                        # xlLabelPositionInsideBase = 4. This sets the actual Excel Label Options > Label Position.
                        $label.Position = $DataLabelPosition
                    }
                    catch {
                        # Ignore label position errors.
                    }

                    try {
                        # Excel uses points for text margins. 0.2 inch = 14.4 points.
                        # This sets the Data Label text box left margin rather than moving the label object.
                        $label.Format.TextFrame2.MarginLeft = $DataLabelLeftMarginPoints
                    }
                    catch {
                        try {
                            $label.TextFrame2.MarginLeft = $DataLabelLeftMarginPoints
                        }
                        catch {
                            # Ignore label margin errors.
                        }
                    }
                }
                finally {
                    Release-ComObject $labelTextCell
                    Release-ComObject $label
                    Release-ComObject $labelPoint
                }
            }

            try {
                # Re-apply the position to the full DataLabels collection after all point labels exist.
                # This is the setting reflected under Excel Label Options > Label Position.
                $labelDataLabels = $labelSeries.DataLabels()
                $labelDataLabels.Position = $DataLabelPosition
            }
            catch {
                # Ignore final data-label collection position errors.
            }
        }
        catch {
            Write-Host "Warning: Chart was created, but above-column labels could not be fully applied for '$Title'." -ForegroundColor Yellow
        }
    }
    finally {
        Release-ComObject $categoryAxis
        Release-ComObject $valueAxis
        Release-ComObject $labelDataLabels
        Release-ComObject $chartGroup
        Release-ComObject $labelTextRange
        Release-ComObject $labelSpacerRange
        Release-ComObject $labelTextEnd
        Release-ComObject $labelTextStart
        Release-ComObject $labelSpacerEnd
        Release-ComObject $labelSpacerStart
        Release-ComObject $totalRange
        Release-ComObject $practiceRange
        Release-ComObject $vulnRange
        Release-ComObject $categoryRange
        Release-ComObject $labelSeries
        Release-ComObject $practiceSeries
        Release-ComObject $vulnSeries
        Release-ComObject $seriesCollection
        Release-ComObject $chart
        Release-ComObject $chartObject
    }
}

function Add-ClusteredColumnChart {
    <#
        A clustered column chart (series side by side) with the values shown above the columns.
        -Series is a list of objects with Name, RangeAddress (the values, on the source worksheet), and Color (an Excel BGR number).
    #>
    param(
        [Parameter(Mandatory)]
        [object]$ChartWorksheet,

        [Parameter(Mandatory)]
        [object]$SourceWorksheet,

        [Parameter(Mandatory)]
        [string]$Title,

        [Parameter(Mandatory)]
        [string]$CategoryRangeAddress,

        [Parameter(Mandatory)]
        [object[]]$Series,

        [Parameter(Mandatory)]
        [double]$Left,

        [Parameter(Mandatory)]
        [double]$Top,

        [double]$Width = 620,

        [double]$Height = 330
    )

    $chartObject = $null
    $chart = $null
    $legend = $null
    $seriesCollection = $null
    $categoryRange = $null
    $chartGroup = $null
    $valueAxis = $null

    try {
        $chartObject = $ChartWorksheet.ChartObjects().Add($Left, $Top, $Width, $Height)
        $chart = $chartObject.Chart

        # xlColumnClustered = 51
        $chart.ChartType = 51
        $chart.HasTitle = $true
        $chart.ChartTitle.Text = $Title
        $chart.HasLegend = $true

        try {
            # xlLegendPositionBottom = -4107
            $legend = $chart.Legend
            $legend.Position = -4107
        }
        catch {
            # The default legend position is fine.
        }

        try {
            $chart.PlotVisibleOnly = $false
        }
        catch {
            # Some Excel versions reject this depending on chart state.
        }

        $categoryRange = $SourceWorksheet.Range($CategoryRangeAddress)
        $seriesCollection = $chart.SeriesCollection()

        foreach ($definition in $Series) {
            $valueRange = $null
            $newSeries = $null
            $labels = $null

            try {
                $valueRange = $SourceWorksheet.Range([string]$definition.RangeAddress)
                $newSeries = $seriesCollection.NewSeries()
                $newSeries.Name = [string]$definition.Name
                $newSeries.XValues = $categoryRange
                $newSeries.Values = $valueRange

                try {
                    $newSeries.Format.Fill.ForeColor.RGB = [int]$definition.Color
                }
                catch {
                    # Ignore chart color formatting failures.
                }

                try {
                    # Values above the columns (xlLabelPositionOutsideEnd = 2).
                    $newSeries.HasDataLabels = $true
                    $labels = $newSeries.DataLabels()
                    $labels.Font.Size = 9
                    $labels.Position = 2
                }
                catch {
                    # The chart is still readable without data labels.
                }
            }
            finally {
                Release-ComObject $labels
                Release-ComObject $newSeries
                Release-ComObject $valueRange
            }
        }

        try {
            $chartGroup = $chart.ChartGroups(1)
            $chartGroup.GapWidth = 80
        }
        catch {
            # Ignore chart group spacing failures.
        }

        try {
            # xlValue = 2
            $valueAxis = $chart.Axes(2)
            $valueAxis.HasMajorGridlines = $true
            $valueAxis.MinimumScale = 0
        }
        catch {
            # Ignore value axis formatting issues.
        }
    }
    finally {
        Release-ComObject $valueAxis
        Release-ComObject $chartGroup
        Release-ComObject $categoryRange
        Release-ComObject $seriesCollection
        Release-ComObject $legend
        Release-ComObject $chart
        Release-ComObject $chartObject
    }
}

function Get-TypeSeverityCountMap {
    param(
        [Parameter(Mandatory)]
        [object]$Rows
    )

    $countMap = @{}
    $includedTypes = @("Vuln", "Practice", "Ig")

    foreach ($typeName in $includedTypes) {
        foreach ($severity in @(5, 4, 3, 2, 1)) {
            $countMap[("{0}|{1}" -f $typeName, $severity)] = 0
        }
    }

    for ($i = 1; $i -lt $Rows.Count; $i++) {
        $row = $Rows[$i]
        $type = Get-NormalizedType -TypeValue (Get-RowValue -Row $row -Index 7)
        $severityValue = [string](Get-RowValue -Row $row -Index 8)
        $severityValue = $severityValue.Trim()

        $normalizedType = $null

        foreach ($typeName in $includedTypes) {
            if ($type.Equals($typeName, [System.StringComparison]::OrdinalIgnoreCase)) {
                $normalizedType = $typeName
                break
            }
        }

        if ($null -eq $normalizedType) {
            continue
        }

        if ($severityValue -notmatch '^[1-5]$') {
            continue
        }

        $severityNumber = [int]$severityValue
        $mapKey = "{0}|{1}" -f $normalizedType, $severityNumber
        $countMap[$mapKey] = [int]$countMap[$mapKey] + 1
    }

    return $countMap
}

function Set-TypeSeveritySummaryCell {
    param(
        [Parameter(Mandatory)]
        [object]$Worksheet,

        [Parameter(Mandatory)]
        [int]$Row,

        [Parameter(Mandatory)]
        [int]$Column,

        [Parameter(Mandatory)]
        [int]$CurrentCount,

        [Parameter(Mandatory)]
        [int]$PreviousCount
    )

    $cell = $null

    try {
        $cell = $Worksheet.Cells.Item($Row, $Column)

        $change = $CurrentCount - $PreviousCount

        if ($change -gt 0) {
            $changeText = "+{0}" -f $change
        }
        elseif ($change -lt 0) {
            $changeText = "{0}" -f $change
        }
        else {
            $changeText = "-"
        }

        $displayValue = "{0} ({1})" -f $CurrentCount, $changeText

        $cell.NumberFormat = "@"
        $cell.Value2 = $displayValue
        $cell.Font.Bold = $false
        $cell.Font.ColorIndex = -4105

        $changeStart = ([string]$CurrentCount).Length + 3
        $changeLength = $changeText.Length

        if ($changeLength -gt 0) {
            $changeCharacters = $cell.Characters($changeStart, $changeLength)

            if ($change -gt 0) {
                # Red for increased current-month count compared to previous month.
                $changeCharacters.Font.Color = 255
            }
            elseif ($change -lt 0) {
                # Green for decreased current-month count compared to previous month.
                $changeCharacters.Font.Color = 5287936
            }
            else {
                $changeCharacters.Font.Bold = $true
                $changeCharacters.Font.ColorIndex = -4105
            }
        }
    }
    finally {
        Release-ComObject $cell
    }
}

function Add-TypeSeveritySummaryWorksheet {
    param(
        [Parameter(Mandatory)]
        [object]$Workbook,

        [Parameter(Mandatory)]
        [object]$CurrentRows,

        [Parameter(Mandatory)]
        [object]$PreviousRows,

        [Parameter(Mandatory)]
        [string[]]$ExistingSheetNames
    )

    Write-Host "Creating Type Severity worksheet..." -ForegroundColor Cyan

    $sheetName = Get-SafeWorksheetName -Name "Type Severity" -ExistingNames $ExistingSheetNames
    $worksheet = $Workbook.Worksheets.Add()
    $worksheet.Name = $sheetName

    $currentMap = Get-TypeSeverityCountMap -Rows $CurrentRows
    $previousMap = Get-TypeSeverityCountMap -Rows $PreviousRows

    $rows = New-Object System.Collections.Generic.List[object]
    [void]$rows.Add(@("Type Severity Summary", $null, $null, $null, $null, $null))
    [void]$rows.Add(@("Type", "Severity 5", "Severity 4", "Severity 3", "Severity 2", "Severity 1"))
    [void]$rows.Add(@("Vuln", $null, $null, $null, $null, $null))
    [void]$rows.Add(@("Practice", $null, $null, $null, $null, $null))
    [void]$rows.Add(@("Ig", $null, $null, $null, $null, $null))

    Write-RowsToWorksheet -Worksheet $worksheet -Rows $rows

    $typeOrder = @("Vuln", "Practice", "Ig")
    $severityOrder = @(5, 4, 3, 2, 1)

    for ($typeIndex = 0; $typeIndex -lt $typeOrder.Count; $typeIndex++) {
        $worksheetRow = 3 + $typeIndex
        $typeName = $typeOrder[$typeIndex]

        for ($severityIndex = 0; $severityIndex -lt $severityOrder.Count; $severityIndex++) {
            $worksheetColumn = 2 + $severityIndex
            $severity = $severityOrder[$severityIndex]
            $mapKey = "{0}|{1}" -f $typeName, $severity

            $currentCount = [int]$currentMap[$mapKey]
            $previousCount = [int]$previousMap[$mapKey]

            Set-TypeSeveritySummaryCell `
                -Worksheet $worksheet `
                -Row $worksheetRow `
                -Column $worksheetColumn `
                -CurrentCount $currentCount `
                -PreviousCount $previousCount
        }
    }

    $titleRange = $null
    $headerRange = $null
    $usedRange = $null

    try {
        $usedRange = $worksheet.Range("A1:F5")
        $usedRange.HorizontalAlignment = -4108
        $usedRange.VerticalAlignment = -4108
        $usedRange.WrapText = $false

        $titleRange = $worksheet.Range("A1:F1")
        $titleRange.Font.Bold = $true
        $titleRange.Font.Size = 12

        # xlLeft = -4131. Keep the table title/header left-aligned.
        $titleRange.HorizontalAlignment = -4131

        $headerRange = $worksheet.Range("A2:F2")
        $headerRange.Font.Bold = $true
        $headerRange.Interior.ColorIndex = 15

        [void]$worksheet.Columns.Item("A:F").AutoFit()
        $worksheet.Rows.RowHeight = 15
    }
    finally {
        Release-ComObject $usedRange
        Release-ComObject $headerRange
        Release-ComObject $titleRange
    }

    return ,$worksheet
}

function Add-StatsChartsWorksheet {
    param(
        [Parameter(Mandatory)]
        [object]$Workbook,

        [Parameter(Mandatory)]
        [object]$CurrentRows,

        [Parameter(Mandatory)]
        [object]$PreviousRows,

        # The result of Get-ComparisonData (its Counts are used for the new / unchanged / resolved chart).
        [Parameter(Mandatory)]
        [object]$ComparisonData,

        [Parameter(Mandatory)]
        [string[]]$ExistingSheetNames
    )

    Write-Host "Creating Stats charts worksheet..." -ForegroundColor Cyan

    $sheetName = Get-SafeWorksheetName -Name "Stats charts" -ExistingNames $ExistingSheetNames
    $worksheet = $Workbook.Worksheets.Add()
    $worksheet.Name = $sheetName
    $worksheet.Rows.RowHeight = 15

    $ipChartRows = Get-TopIpChartStats -CurrentRows $CurrentRows
    $qidChartRows = Get-TopQidChartStats -CurrentRows $CurrentRows

    if ($ipChartRows.Count -le 1 -and $qidChartRows.Count -le 1) {
        $messageCell = $worksheet.Cells.Item(1, 1)
        $messageCell.Value2 = "No Vuln or Practice rows were found in the current CSV, so no charts were created."
        Release-ComObject $messageCell
    }

    $helperStartColumn = 53
    $ipHelperStartRow = 1
    $qidHelperStartRow = 35

    Write-HelperRowsToWorksheet -Worksheet $worksheet -Rows $ipChartRows -StartRow $ipHelperStartRow -StartColumn $helperStartColumn
    Write-HelperRowsToWorksheet -Worksheet $worksheet -Rows $qidChartRows -StartRow $qidHelperStartRow -StartColumn $helperStartColumn

    $headerRange = $worksheet.Range("BA1:BD1")
    $headerRange.Font.Bold = $true
    Release-ComObject $headerRange

    $headerRange = $worksheet.Range("BA35:BD35")
    $headerRange.Font.Bold = $true
    Release-ComObject $headerRange

    if ($ipChartRows.Count -gt 1) {
        $ipStartDataRow = $ipHelperStartRow + 1
        $ipEndDataRow = $ipHelperStartRow + $ipChartRows.Count - 1

        Add-StackedBarChart `
            -ChartWorksheet $worksheet `
            -SourceWorksheet $worksheet `
            -Title "Top 25 IPs by QID Count - Vuln and Practice" `
            -CategoryRangeAddress ("BA{0}:BA{1}" -f $ipStartDataRow, $ipEndDataRow) `
            -VulnRangeAddress ("BB{0}:BB{1}" -f $ipStartDataRow, $ipEndDataRow) `
            -PracticeRangeAddress ("BC{0}:BC{1}" -f $ipStartDataRow, $ipEndDataRow) `
            -TotalRangeAddress ("BD{0}:BD{1}" -f $ipStartDataRow, $ipEndDataRow) `
            -Left 20 `
            -Top 20 `
            -GridlinesAboveHighestValue 3 `
            -LabelSpacerPercent 0.45 `
            -MinimumLabelSpacer 12 `
            -DataLabelPosition 4 `
            -DataLabelLeftMarginPoints 14.4
    }

    if ($qidChartRows.Count -gt 1) {
        $qidStartDataRow = $qidHelperStartRow + 1
        $qidEndDataRow = $qidHelperStartRow + $qidChartRows.Count - 1

        Add-StackedBarChart `
            -ChartWorksheet $worksheet `
            -SourceWorksheet $worksheet `
            -Title "Top 25 QIDs by Total Hosts - Vuln and Practice" `
            -CategoryRangeAddress ("BA{0}:BA{1}" -f $qidStartDataRow, $qidEndDataRow) `
            -VulnRangeAddress ("BB{0}:BB{1}" -f $qidStartDataRow, $qidEndDataRow) `
            -PracticeRangeAddress ("BC{0}:BC{1}" -f $qidStartDataRow, $qidEndDataRow) `
            -TotalRangeAddress ("BD{0}:BD{1}" -f $qidStartDataRow, $qidEndDataRow) `
            -Left 20 `
            -Top 420 `
            -GridlinesAboveHighestValue 2 `
            -LabelSpacerPercent 0.19 `
            -MinimumLabelSpacer 5 `
            -DataLabelPosition 4 `
            -DataLabelLeftMarginPoints 14.4
    }

    # ---- Chart 3: Vuln and Practice findings by severity, prior month next to current month.
    $currentSeverityMap = Get-TypeSeverityCountMap -Rows $CurrentRows
    $previousSeverityMap = Get-TypeSeverityCountMap -Rows $PreviousRows
    $severityRows = New-Object System.Collections.Generic.List[object]
    [void]$severityRows.Add(@("Severity", "Prior month", "Current month"))
    $severityHasData = $false

    foreach ($severity in @(5, 4, 3, 2, 1)) {
        $priorCount = [int]$previousSeverityMap[("Vuln|{0}" -f $severity)] + [int]$previousSeverityMap[("Practice|{0}" -f $severity)]
        $currentCount = [int]$currentSeverityMap[("Vuln|{0}" -f $severity)] + [int]$currentSeverityMap[("Practice|{0}" -f $severity)]

        if ($priorCount -gt 0 -or $currentCount -gt 0) {
            $severityHasData = $true
        }

        [void]$severityRows.Add(@(("Severity {0}" -f $severity), $priorCount, $currentCount))
    }

    # ---- Chart 4: Vuln and Practice findings that are new, unchanged, or resolved (the Changes and Unchanged worksheets).
    $statusRows = New-Object System.Collections.Generic.List[object]
    [void]$statusRows.Add(@("Type", "New (only in current month)", "Unchanged (in both months)", "Resolved (only in prior month)"))
    $statusHasData = $false

    foreach ($typeName in @("Vuln", "Practice")) {
        $newCount = [int]$ComparisonData.Counts[("New|" + $typeName)]
        $unchangedCount = [int]$ComparisonData.Counts[("Unchanged|" + $typeName)]
        $resolvedCount = [int]$ComparisonData.Counts[("Resolved|" + $typeName)]

        if ($newCount -gt 0 -or $unchangedCount -gt 0 -or $resolvedCount -gt 0) {
            $statusHasData = $true
        }

        [void]$statusRows.Add(@($typeName, $newCount, $unchangedCount, $resolvedCount))
    }

    $severityHelperRow = 70
    $statusHelperRow = 80

    Write-HelperRowsToWorksheet -Worksheet $worksheet -Rows $severityRows -StartRow $severityHelperRow -StartColumn $helperStartColumn
    Write-HelperRowsToWorksheet -Worksheet $worksheet -Rows $statusRows -StartRow $statusHelperRow -StartColumn $helperStartColumn

    $headerRange = $worksheet.Range(("BA{0}:BC{0}" -f $severityHelperRow))
    $headerRange.Font.Bold = $true
    Release-ComObject $headerRange

    $headerRange = $worksheet.Range(("BA{0}:BD{0}" -f $statusHelperRow))
    $headerRange.Font.Bold = $true
    Release-ComObject $headerRange

    # Gray = prior month or unchanged, blue = current month, red = new (only in the current month), green = resolved (only in the prior month).
    $grayColor = 8421504
    $blueColor = 12611584
    $redColor = 255
    $greenColor = 5287936

    if ($severityHasData) {
        Add-ClusteredColumnChart `
            -ChartWorksheet $worksheet `
            -SourceWorksheet $worksheet `
            -Title "Vuln and Practice findings by severity - prior month vs current month" `
            -CategoryRangeAddress ("BA{0}:BA{1}" -f ($severityHelperRow + 1), ($severityHelperRow + 5)) `
            -Series @(
                [pscustomobject]@{ Name = "Prior month"; RangeAddress = ("BB{0}:BB{1}" -f ($severityHelperRow + 1), ($severityHelperRow + 5)); Color = $grayColor },
                [pscustomobject]@{ Name = "Current month"; RangeAddress = ("BC{0}:BC{1}" -f ($severityHelperRow + 1), ($severityHelperRow + 5)); Color = $blueColor }
            ) `
            -Left 20 `
            -Top 820
    }

    if ($statusHasData) {
        Add-ClusteredColumnChart `
            -ChartWorksheet $worksheet `
            -SourceWorksheet $worksheet `
            -Title "Vuln and Practice findings - new, unchanged, and resolved" `
            -CategoryRangeAddress ("BA{0}:BA{1}" -f ($statusHelperRow + 1), ($statusHelperRow + 2)) `
            -Series @(
                [pscustomobject]@{ Name = "New"; RangeAddress = ("BB{0}:BB{1}" -f ($statusHelperRow + 1), ($statusHelperRow + 2)); Color = $redColor },
                [pscustomobject]@{ Name = "Unchanged"; RangeAddress = ("BC{0}:BC{1}" -f ($statusHelperRow + 1), ($statusHelperRow + 2)); Color = $grayColor },
                [pscustomobject]@{ Name = "Resolved"; RangeAddress = ("BD{0}:BD{1}" -f ($statusHelperRow + 1), ($statusHelperRow + 2)); Color = $greenColor }
            ) `
            -Left 660 `
            -Top 820
    }

    return ,$worksheet
}

# ------------------------------------------------------------
# Workbook build
# ------------------------------------------------------------

function New-ComparisonWorkbook {
    # Builds the comparison workbook with Excel and saves it. Throws if anything fails; Excel is always closed.
    param(
        [Parameter(Mandatory)]
        [System.IO.FileInfo]$CurrentCsv,

        [Parameter(Mandatory)]
        [System.IO.FileInfo]$PreviousCsv,

        [Parameter(Mandatory)]
        [object]$CurrentData,

        [Parameter(Mandatory)]
        [object]$PreviousData,

        [Parameter(Mandatory)]
        [string]$CurrentSheetBase,

        [Parameter(Mandatory)]
        [string]$PreviousSheetBase,

        [Parameter(Mandatory)]
        [string]$OutputWorkbookPath
    )

    $excel = $null
    $workbook = $null
    $defaultSheet = $null
    $currentImport = $null
    $previousImport = $null
    $currentWorksheet = $null
    $previousWorksheet = $null
    $comparisonWorksheet = $null
    $comparisonData = $null
    $unchangedWorksheet = $null
    $secondSheet = $null
    $statsTablesResult = $null
    $statsTopIpsWorksheet = $null
    $statsTopQidsWorksheet = $null
    $typeSeveritySummaryWorksheet = $null
    $statsChartsWorksheet = $null
    $firstSheet = $null
    $comparisonTopLeft = $null

    try {
        Write-ConsoleProgress -PercentComplete 20 -Activity "Compare Qualys CSVs" -Status "Starting Excel and creating workbook..."
        $excel = New-Object -ComObject Excel.Application
        $excel.Visible = $false
        $excel.DisplayAlerts = $false
        $excel.ScreenUpdating = $false
        $excel.EnableEvents = $false

        $workbook = $excel.Workbooks.Add()
        $defaultSheet = $workbook.Worksheets.Item(1)

        while ($workbook.Worksheets.Count -gt 1) {
            $sheetToDelete = $workbook.Worksheets.Item($workbook.Worksheets.Count)
            $sheetToDelete.Delete()
            Release-ComObject $sheetToDelete
        }

        $existingSheetNames = @()

        $currentSheetName = Get-SafeWorksheetName -Name $CurrentSheetBase -ExistingNames $existingSheetNames
        $existingSheetNames += $currentSheetName

        $previousSheetName = Get-SafeWorksheetName -Name $PreviousSheetBase -ExistingNames $existingSheetNames
        $existingSheetNames += $previousSheetName

        Write-Host ("Worksheet names: current month = '{0}', prior month = '{1}'" -f $currentSheetName, $previousSheetName) -ForegroundColor Gray

        Write-ConsoleProgress -PercentComplete 30 -Activity "Compare Qualys CSVs" -Status "Importing current CSV..."
        $currentImport = Add-CsvToWorkbook -Workbook $workbook -CsvFile $CurrentCsv -WorksheetName $currentSheetName -Data $CurrentData
        $currentWorksheet = $currentImport.Worksheet

        Write-ConsoleProgress -PercentComplete 45 -Activity "Compare Qualys CSVs" -Status "Importing previous CSV..."
        $previousImport = Add-CsvToWorkbook -Workbook $workbook -CsvFile $PreviousCsv -WorksheetName $previousSheetName -Data $PreviousData
        $previousWorksheet = $previousImport.Worksheet

        Write-ConsoleProgress -PercentComplete 55 -Activity "Compare Qualys CSVs" -Status "Comparing the two months..."
        $comparisonData = Get-ComparisonData `
            -CurrentWorksheetName $currentSheetName `
            -CurrentRows $currentImport.Rows `
            -PreviousWorksheetName $previousSheetName `
            -PreviousRows $previousImport.Rows `
            -CurrentKeys $CurrentData.RowKeys `
            -PreviousKeys $PreviousData.RowKeys `
            -CurrentKeySet $CurrentData.KeySet `
            -PreviousKeySet $PreviousData.KeySet

        $comparisonWorksheet = @(
            Add-ChangesWorksheet `
                -Workbook $workbook `
                -ComparisonData $comparisonData `
                -ExistingSheetNames $existingSheetNames
        )[-1]

        $existingSheetNames += $comparisonWorksheet.Name

        $unchangedWorksheet = @(
            Add-UnchangedWorksheet `
                -Workbook $workbook `
                -ComparisonData $comparisonData `
                -ExistingSheetNames $existingSheetNames
        )[-1]

        $existingSheetNames += $unchangedWorksheet.Name

        Write-ConsoleProgress -PercentComplete 65 -Activity "Compare Qualys CSVs" -Status "Creating grouped stats table worksheets..."
        $statsTablesResult = @(
            Add-StatsTablesWorksheet `
                -Workbook $workbook `
                -CurrentRows $currentImport.Rows `
                -PreviousRows $previousImport.Rows `
                -ExistingSheetNames $existingSheetNames
        )[-1]

        $statsTopIpsWorksheet = $statsTablesResult.IpWorksheet
        $statsTopQidsWorksheet = $statsTablesResult.QidWorksheet
        $existingSheetNames += $statsTopIpsWorksheet.Name
        $existingSheetNames += $statsTopQidsWorksheet.Name

        Write-ConsoleProgress -PercentComplete 75 -Activity "Compare Qualys CSVs" -Status "Creating type severity summary worksheet..."
        $typeSeveritySummaryWorksheet = @(
            Add-TypeSeveritySummaryWorksheet `
                -Workbook $workbook `
                -CurrentRows $currentImport.Rows `
                -PreviousRows $previousImport.Rows `
                -ExistingSheetNames $existingSheetNames
        )[-1]

        $existingSheetNames += $typeSeveritySummaryWorksheet.Name

        Write-ConsoleProgress -PercentComplete 80 -Activity "Compare Qualys CSVs" -Status "Creating stats charts..."
        $statsChartsWorksheet = @(
            Add-StatsChartsWorksheet `
                -Workbook $workbook `
                -CurrentRows $currentImport.Rows `
                -PreviousRows $previousImport.Rows `
                -ComparisonData $comparisonData `
                -ExistingSheetNames $existingSheetNames
        )[-1]

        $existingSheetNames += $statsChartsWorksheet.Name

        Write-ConsoleProgress -PercentComplete 90 -Activity "Compare Qualys CSVs" -Status "Finalizing workbook layout..."
        if ($workbook.Worksheets.Count -gt 1 -and $null -ne $defaultSheet) {
            $defaultSheet.Delete()
        }

        $firstSheet = $workbook.Worksheets.Item(1)

        if ($comparisonWorksheet.Name -ne $firstSheet.Name) {
            $comparisonWorksheet.Move($firstSheet)
        }

        Release-ComObject $firstSheet
        $firstSheet = $null

        # Unchanged is the second worksheet, right after Changes.
        $secondSheet = $workbook.Worksheets.Item(2)

        if ($unchangedWorksheet.Name -ne $secondSheet.Name) {
            $unchangedWorksheet.Move($secondSheet)
        }

        Release-ComObject $secondSheet
        $secondSheet = $null

        $comparisonData = $null

        [void]$comparisonWorksheet.Activate()
        $comparisonTopLeft = $comparisonWorksheet.Range("A1")
        [void]$comparisonTopLeft.Select()

        Write-ConsoleProgress -PercentComplete 95 -Activity "Compare Qualys CSVs" -Status "Saving workbook..."
        $xlOpenXMLWorkbook = 51
        $workbook.SaveAs($OutputWorkbookPath, $xlOpenXMLWorkbook)
    }
    finally {
        Release-ComObject $comparisonTopLeft
        Release-ComObject $secondSheet
        Release-ComObject $firstSheet

        if ($null -ne $workbook) {
            try { $workbook.Close($false) } catch { }
        }

        if ($null -ne $excel) {
            try {
                $excel.ScreenUpdating = $true
                $excel.DisplayAlerts = $true
                $excel.EnableEvents = $true
                $excel.Quit()
            }
            catch {
                # Excel may already be gone after an error.
            }
        }

        Release-ComObject $statsChartsWorksheet
        Release-ComObject $typeSeveritySummaryWorksheet
        Release-ComObject $statsTopQidsWorksheet
        Release-ComObject $statsTopIpsWorksheet
        Release-ComObject $unchangedWorksheet
        Release-ComObject $comparisonWorksheet
        Release-ComObject $currentWorksheet
        Release-ComObject $previousWorksheet
        Release-ComObject $defaultSheet
        Release-ComObject $workbook
        Release-ComObject $excel

        [System.GC]::Collect()
        [System.GC]::WaitForPendingFinalizers()
    }

    # Confirm the workbook was actually written before reporting success or opening it.
    if (-not (Test-Path -LiteralPath $OutputWorkbookPath -PathType Leaf)) {
        throw "Excel finished without an error, but the output workbook was not found: $OutputWorkbookPath"
    }

    if ((Get-Item -LiteralPath $OutputWorkbookPath).Length -eq 0) {
        throw "The output workbook was created but is empty: $OutputWorkbookPath"
    }
}

# ------------------------------------------------------------
# One pass: read and check the files, then build the workbook
# ------------------------------------------------------------

function Invoke-ComparisonRun {
    <#
        Returns "Created" when the workbook was built, or "Back" when the user answered No to a data warning
        and the window should be shown again. Errors are thrown.
    #>
    param(
        [Parameter(Mandatory)]
        [object]$Selection
    )

    $currentCsv = $Selection.CurrentCsv
    $previousCsv = $Selection.PreviousCsv
    $outputWorkbookPath = $Selection.OutputPath

    # Nothing from an earlier pass (the script starts over after every workbook) is kept in memory.
    $Script:VulnPracticeCache = @{}

    # Start the elapsed-time clock when processing begins, not while the window was open.
    $Script:CompareQualysCsvsStartTime = Get-Date

    Write-Host ""
    Write-Host "Selected current CSV : $($currentCsv.FullName)" -ForegroundColor Green
    Write-Host "Selected previous CSV: $($previousCsv.FullName)" -ForegroundColor Green
    Write-Host "Output workbook      : $outputWorkbookPath" -ForegroundColor Green

    # Read and check both CSV files before Excel is started.
    Write-ConsoleProgress -PercentComplete 10 -Activity "Compare Qualys CSVs" -Status "Reading and checking the CSV files..."
    $currentData = Read-InternalCsvRows -CsvPath $currentCsv.FullName
    $previousData = Read-InternalCsvRows -CsvPath $previousCsv.FullName

    # The launch time is now worked out from every row, not just the start of each file.
    $currentInfo = Update-QualysInfoFromRows -Info $Selection.CurrentInfo -File $currentCsv -Rows $currentData.Rows
    $previousInfo = Update-QualysInfoFromRows -Info $Selection.PreviousInfo -File $previousCsv -Rows $previousData.Rows

    # Internal / external detection on every IP address in each file.
    $currentProfile = Get-QualysNetworkProfileFromRows -Rows $currentData.Rows
    $previousProfile = Get-QualysNetworkProfileFromRows -Rows $previousData.Rows

    Write-Host ""
    Write-CsvImportSummary -Label "Current CSV " -CsvFile $currentCsv -Data $currentData -Info $currentInfo -NetworkProfile $currentProfile
    Write-CsvImportSummary -Label "Previous CSV" -CsvFile $previousCsv -Data $previousData -Info $previousInfo -NetworkProfile $previousProfile

    # An Excel worksheet holds at most 1,048,576 rows (the header is one of them).
    foreach ($limitCheck in @(@("current month", $currentData), @("prior month", $previousData))) {
        if ($limitCheck[1].Rows.Count -gt 1048576) {
            throw ("The {0} CSV has {1:N0} data rows, but an Excel worksheet holds at most 1,048,575. It is too large for one worksheet." -f $limitCheck[0], $limitCheck[1].DataRowCount)
        }
    }

    $logicChecks = Get-CsvLogicChecks `
        -CurrentData $currentData `
        -PreviousData $previousData `
        -CurrentProfile $currentProfile `
        -PreviousProfile $previousProfile `
        -CurrentInfo $currentInfo `
        -PreviousInfo $previousInfo

    foreach ($note in $logicChecks.Notes) {
        Write-Host ("NOTE: {0}" -f $note) -ForegroundColor Yellow
    }

    # Scans launched near midnight: say which date basis is used for the worksheet names.
    foreach ($dateNote in @((Get-QualysApproximateDateNote -Info $currentInfo -Label "Current month CSV"), (Get-QualysApproximateDateNote -Info $previousInfo -Label "Prior month CSV"))) {
        if ($null -ne $dateNote) {
            Write-Host ("NOTE: {0}" -f $dateNote) -ForegroundColor Yellow
        }
    }

    if ($logicChecks.Warnings.Count -gt 0) {
        foreach ($warning in $logicChecks.Warnings) {
            Write-Host ("WARNING: {0}" -f ($warning -replace "(\r?\n)+", " ")) -ForegroundColor Yellow
        }

        $warningMessage = ($logicChecks.Warnings -join "`r`n`r`n----------`r`n`r`n") +
            "`r`n`r`nContinue anyway?`r`n(Choose No to go back and change the files.)"

        $warningAnswer = [System.Windows.Forms.MessageBox]::Show(
            $warningMessage,
            "Check the CSV data before continuing",
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning,
            [System.Windows.Forms.MessageBoxDefaultButton]::Button2
        )

        if ($warningAnswer -ne [System.Windows.Forms.DialogResult]::Yes) {
            Write-Host "Returning to the file selection window." -ForegroundColor Yellow
            return "Back"
        }
    }

    # Worksheet names are the scan launch dates (yyyyMMdd). A file without a launch date keeps its file name.
    $sheetNames = Get-QualysSheetNames -CurrentInfo $currentInfo -PreviousInfo $previousInfo -CurrentFile $currentCsv -PreviousFile $previousCsv

    Write-ConsoleProgress -PercentComplete 15 -Activity "Compare Qualys CSVs" -Status "CSV files checked. Starting workbook build..."

    $Script:CellsTruncatedCount = 0
    $Script:CellsEscapedCount = 0

    # Excel returns values from some calls (for example Delete); nothing from the build is part of this function's result.
    [void](New-ComparisonWorkbook `
        -CurrentCsv $currentCsv `
        -PreviousCsv $previousCsv `
        -CurrentData $currentData `
        -PreviousData $previousData `
        -CurrentSheetBase $sheetNames.Current `
        -PreviousSheetBase $sheetNames.Previous `
        -OutputWorkbookPath $outputWorkbookPath)

    $Script:VulnPracticeCache = @{}

    Write-ConsoleProgress -PercentComplete 100 -Activity "Compare Qualys CSVs" -Status "Workbook created successfully."

    if ($Script:CellsTruncatedCount -gt 0) {
        Write-Host ("NOTE: {0} cell(s) were longer than Excel's limit of 32,767 characters and were shortened." -f $Script:CellsTruncatedCount) -ForegroundColor Yellow
    }

    if ($Script:CellsEscapedCount -gt 0) {
        Write-Host ("NOTE: {0} cell(s) start with = + - or @ and were stored as text so Excel does not read them as formulas." -f $Script:CellsEscapedCount) -ForegroundColor Yellow
    }

    $totalElapsed = (Get-Date) - $Script:CompareQualysCsvsStartTime
    $totalElapsedText = "{0:00}:{1:00}:{2:00}" -f [int][Math]::Floor($totalElapsed.TotalHours), $totalElapsed.Minutes, $totalElapsed.Seconds

    Write-Host ""
    Write-Host "Workbook created successfully:" -ForegroundColor Green
    Write-Host $outputWorkbookPath -ForegroundColor Green
    Write-Host ("Total elapsed time  : {0}" -f $totalElapsedText) -ForegroundColor Green

    Write-Host ""
    Write-Host "Opening workbook..." -ForegroundColor Cyan

    # The workbook exists at this point. Failing to open it (no program for .xlsx, Excel busy) must not look like a failed build.
    try {
        Invoke-Item -LiteralPath $outputWorkbookPath
    }
    catch {
        $openProblem = $_.Exception.Message
        Write-Host ("NOTE: the workbook was created but could not be opened automatically: {0}" -f $openProblem) -ForegroundColor Yellow

        [void][System.Windows.Forms.MessageBox]::Show(
            ("The workbook was created, but it could not be opened automatically:`r`n`r`n{0}`r`n`r`nOpen it from:`r`n{1}" -f $openProblem, $outputWorkbookPath),
            "Compare Qualys CSVs",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Information
        )
    }

    return "Created"
}

# ------------------------------------------------------------
# Main Script
# ------------------------------------------------------------

Write-Host ""

if ($null -eq [type]::GetTypeFromProgID("Excel.Application")) {
    throw "Microsoft Excel does not appear to be installed. This script requires Excel (COM automation)."
}

# The script starts over after every workbook, and after a data warning is answered No, until the user chooses Exit.
$prefill = $null
$pass = 0
$windowFailures = 0

while ($true) {
    $pass++
    $Script:CompareQualysCsvsStartTime = $null

    # The date and time this pass started: the second part of the default output file name.
    $runStamp = (Get-Date).ToString("yyyyMMdd_HHmm", [System.Globalization.CultureInfo]::InvariantCulture)

    if ($pass -gt 1) {
        Write-Host ""
        Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "Ready for the next comparison. Choose Exit in the window to quit." -ForegroundColor Cyan
    }

    Write-ConsoleProgress -PercentComplete 0 -Activity "Compare Qualys CSVs" -Status "Waiting for file selections..."

    $selection = $null

    try {
        $selection = Show-CompareQualysCsvsWindow `
            -InitialDirectory $InitialDirectory `
            -RunStamp $runStamp `
            -Prefill $prefill

        $windowFailures = 0
    }
    catch {
        # The window itself failed. Show why, and try once more; three failures in a row end the script instead of looping forever.
        $windowFailures++
        $windowError = $_.Exception.Message

        Write-Host ""
        Write-Host ("ERROR: the window failed: {0}" -f ($windowError -replace "(\r?\n)+", " ")) -ForegroundColor Red

        if ($windowFailures -ge 3) {
            Write-Host "The window failed three times in a row, so the script is ending." -ForegroundColor Red
            break
        }

        [void][System.Windows.Forms.MessageBox]::Show(
            ("The window could not be shown.`r`n`r`n{0}`r`n`r`nThe script will try again." -f $windowError),
            "Compare Qualys CSVs",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        )

        continue
    }

    if ($null -eq $selection) {
        break
    }

    # Kept so the window can be filled in again if this pass has to go back or fails.
    $prefill = @{
        Current    = $selection.CurrentCsv.FullName
        Previous   = $selection.PreviousCsv.FullName
        Output     = $selection.OutputPath
        OutputAuto = [bool]$selection.OutputAuto
    }

    try {
        $outcome = @(Invoke-ComparisonRun -Selection $selection)[-1]

        if ($outcome -eq "Created") {
            # Start from the beginning: empty window, defaults again.
            $prefill = $null
        }
    }
    catch {
        $errorText = $_.Exception.Message
        $Script:VulnPracticeCache = @{}
        Write-Host ""
        Write-Host ("ERROR: {0}" -f ($errorText -replace "(\r?\n)+", " ")) -ForegroundColor Red

        try {
            Write-Host ("At: {0}" -f $_.InvocationInfo.PositionMessage) -ForegroundColor DarkRed
        }
        catch {
            # No position information for this error.
        }

        [void][System.Windows.Forms.MessageBox]::Show(
            ("The workbook could not be created.`r`n`r`n{0}`r`n`r`nYour selections are kept. You can change them and try again, or choose Exit." -f $errorText),
            "Compare Qualys CSVs",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        )
    }

    # Give the memory of the large CSV files back before the next pass.
    [System.GC]::Collect()
    [System.GC]::WaitForPendingFinalizers()
}

# Nothing is kept after the script ends.
$Script:VulnPracticeCache = @{}
$Script:QualysScanCache = $null
$Script:QualysTemplateCache = $null
$Script:QualysQuickInfoCache = @{}
$Script:QualysApprovedHosts = @{}

Write-Host ""
Write-Host "Exited. No more workbooks will be created." -ForegroundColor Yellow
