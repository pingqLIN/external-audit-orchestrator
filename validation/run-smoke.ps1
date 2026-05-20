[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path -LiteralPath (Join-Path -Path $PSScriptRoot -ChildPath "..")).Path
$scriptsRoot = Join-Path -Path $repoRoot -ChildPath "scripts"

function Assert-Condition {
    param(
        [Parameter(Mandatory = $true)]
        [bool]$Condition,

        [Parameter(Mandatory = $true)]
        [string]$Message
    )

    if (-not $Condition) {
        throw $Message
    }
}

function Assert-PathExists {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    Assert-Condition -Condition (Test-Path -LiteralPath $Path) -Message "Expected path to exist: $Path"
}

function Invoke-Checked {
    param(
        [Parameter(Mandatory = $true)]
        [scriptblock]$ScriptBlock,

        [Parameter(Mandatory = $true)]
        [string]$Label
    )

    Write-Host "[smoke] $Label"
    & $ScriptBlock
}

function Assert-OutputContains {
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Output,

        [Parameter(Mandatory = $true)]
        [string]$Expected,

        [Parameter(Mandatory = $true)]
        [string]$Message
    )

    Assert-Condition -Condition (($Output -join "`n").Contains($Expected)) -Message $Message
}

Invoke-Checked -Label "PowerShell parser checks" -ScriptBlock {
    foreach ($script in (Get-ChildItem -LiteralPath $scriptsRoot -Filter "*.ps1" -File)) {
        $tokens = $null
        $parseErrors = $null
        [System.Management.Automation.Language.Parser]::ParseFile($script.FullName, [ref]$tokens, [ref]$parseErrors) | Out-Null
        if ($parseErrors.Count -gt 0) {
            $messages = ($parseErrors | ForEach-Object { "$($_.Extent.StartLineNumber): $($_.Message)" }) -join "; "
            throw "Parser errors in $($script.FullName): $messages"
        }
    }
}

$tempRoot = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ("external-audit-orchestrator-smoke-" + [guid]::NewGuid().ToString("N"))
$targetProject = Join-Path -Path $tempRoot -ChildPath "target-project"

try {
    New-Item -ItemType Directory -Force -Path $targetProject | Out-Null
    Set-Content -LiteralPath (Join-Path -Path $targetProject -ChildPath "sample.txt") -Value "baseline" -Encoding UTF8
    & git -C $targetProject init -b main | Out-Null
    & git -C $targetProject config user.email "smoke@example.invalid" | Out-Null
    & git -C $targetProject config user.name "Smoke Test" | Out-Null
    & git -C $targetProject add sample.txt | Out-Null
    & git -C $targetProject commit -m "baseline" | Out-Null
    Set-Content -LiteralPath (Join-Path -Path $targetProject -ChildPath "sample.txt") -Value "changed" -Encoding UTF8

    $packetPath = Join-Path -Path $tempRoot -ChildPath "audit-packet.md"
    Invoke-Checked -Label "audit packet generation" -ScriptBlock {
        $builtPacket = & (Join-Path -Path $scriptsRoot -ChildPath "build-audit-packet.ps1") `
            -ProjectPath $targetProject `
            -ScopeType WorkingTree `
            -Summary "Smoke-test audit packet." `
            -Question "Does the packet contain git evidence?" `
            -Check "Smoke test is running." `
            -Reference "local-project|Q:\Projects\tb2-claude-subagent-workflow|TB2 route boundary reference" `
            -OutputPath $packetPath

        Assert-Condition -Condition ([string]$builtPacket -eq $packetPath) -Message "Unexpected packet path: $builtPacket"
        Assert-PathExists -Path $packetPath
        $packetText = Get-Content -LiteralPath $packetPath -Raw
        Assert-Condition -Condition ($packetText.Contains("# Audit Packet")) -Message "Packet missing title."
        Assert-Condition -Condition ($packetText.Contains("sample.txt")) -Message "Packet missing git diff evidence."
    }

    Invoke-Checked -Label "TB2 request export dry-run" -ScriptBlock {
        $output = & (Join-Path -Path $scriptsRoot -ChildPath "export-tb2-audit-request.ps1") `
            -SkillRoot $repoRoot `
            -TargetProject $targetProject `
            -AuditPacketPath $packetPath

        Assert-OutputContains -Output $output -Expected "Dry-run only" -Message "TB2 dry-run did not report dry-run mode."
        Assert-Condition -Condition (-not (Test-Path -LiteralPath (Join-Path -Path $targetProject -ChildPath ".audit\tb2\requests\manifest.json"))) -Message "TB2 dry-run wrote artifacts."
    }

    Invoke-Checked -Label "TB2 request export apply" -ScriptBlock {
        & (Join-Path -Path $scriptsRoot -ChildPath "export-tb2-audit-request.ps1") `
            -SkillRoot $repoRoot `
            -TargetProject $targetProject `
            -AuditPacketPath $packetPath `
            -Apply | Out-Null

        $requestRoot = Join-Path -Path $targetProject -ChildPath ".audit\tb2\requests"
        $manifestPath = Join-Path -Path $requestRoot -ChildPath "manifest.json"
        Assert-PathExists -Path $manifestPath
        foreach ($role in @("product-process", "engineering-test", "compatibility-provenance")) {
            $requestPath = Join-Path -Path $requestRoot -ChildPath "$role.request.json"
            Assert-PathExists -Path $requestPath
            $request = Get-Content -LiteralPath $requestPath -Raw | ConvertFrom-Json
            Assert-Condition -Condition ($request.packet_transport -eq "path-reference") -Message "Unexpected packet transport for $role."
            Assert-Condition -Condition ($request.packet_sha256.Length -eq 64) -Message "Missing packet hash for $role."
            Assert-Condition -Condition ($null -eq $request.packet_inline) -Message "Default TB2 request should not inline packet body."
        }
    }

    Invoke-Checked -Label "Claude bundle dry-run" -ScriptBlock {
        $output = & (Join-Path -Path $scriptsRoot -ChildPath "export-claude-reviewer-bundle.ps1") `
            -SkillRoot $repoRoot `
            -TargetProject $targetProject

        Assert-OutputContains -Output $output -Expected "Dry-run only" -Message "Claude dry-run did not report dry-run mode."
    }

    Invoke-Checked -Label "Codex exec request dry-run" -ScriptBlock {
        $output = & (Join-Path -Path $scriptsRoot -ChildPath "export-codex-exec-request.ps1") `
            -SkillRoot $repoRoot `
            -TargetProject $targetProject `
            -AuditPacketPath $packetPath `
            -StartupGateAnswer Y

        Assert-OutputContains -Output $output -Expected "Dry-run only" -Message "Codex exec dry-run did not report dry-run mode."
    }

    Invoke-Checked -Label "JSON reviewer normalization" -ScriptBlock {
        $resultsRoot = Join-Path -Path $targetProject -ChildPath ".audit\tb2\results"
        New-Item -ItemType Directory -Force -Path $resultsRoot | Out-Null

        foreach ($role in @("product-process", "engineering-test", "compatibility-provenance")) {
            $result = [pscustomobject]@{
                reviewer_id = $role
                verdict = "accept"
                findings = @()
                assumptions = @("Smoke test reviewer result.")
                reference_inputs_used = @([pscustomobject]@{
                    kind = "local-project"
                    target = "Q:\Projects\tb2-claude-subagent-workflow"
                    reason = "TB2 request boundary reference"
                })
                confidence = 0.9
                requires_rerun = $false
            }
            $result | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path -Path $resultsRoot -ChildPath "$role.result.json") -Encoding UTF8
        }

        $reportPath = Join-Path -Path $tempRoot -ChildPath "audit-report.md"
        $normalizedPath = & (Join-Path -Path $scriptsRoot -ChildPath "normalize-audit-report.ps1") `
            -RawReviewPath $resultsRoot `
            -AuditMode tb2-template `
            -ProjectPath $targetProject `
            -Scope "working-tree" `
            -OutputPath $reportPath

        Assert-Condition -Condition ([string]$normalizedPath -eq $reportPath) -Message "Unexpected normalized report path: $normalizedPath"
        $reportText = Get-Content -LiteralPath $reportPath -Raw
        Assert-Condition -Condition ($reportText.Contains("## Disposition`r`n`r`naccept") -or $reportText.Contains("## Disposition`n`naccept")) -Message "Expected accept disposition for clean JSON results."
    }

    Invoke-Checked -Label "partial wrapper normalization" -ScriptBlock {
        $timeoutPath = Join-Path -Path $tempRoot -ChildPath "timeout.result.json"
        [pscustomobject]@{
            reviewer_id = "engineering-test"
            status = "timeout"
            result = $null
            error = "Timed out waiting for reviewer output"
            timed_out = $true
            raw_result_path = $timeoutPath
            validated_at = (Get-Date).ToUniversalTime().ToString("o")
        } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $timeoutPath -Encoding UTF8

        $reportPath = Join-Path -Path $tempRoot -ChildPath "timeout-report.md"
        & (Join-Path -Path $scriptsRoot -ChildPath "normalize-audit-report.ps1") `
            -RawReviewPath $timeoutPath `
            -AuditMode same-provider-subagent `
            -ProjectPath $targetProject `
            -Scope "working-tree" `
            -OutputPath $reportPath | Out-Null

        $reportText = Get-Content -LiteralPath $reportPath -Raw
        Assert-Condition -Condition ($reportText.Contains("fix-and-rerun")) -Message "Expected partial wrapper to force fix-and-rerun."
    }

    Invoke-Checked -Label "unified same-provider flow dry-run" -ScriptBlock {
        $output = & (Join-Path -Path $scriptsRoot -ChildPath "run-external-audit-flow.ps1") `
            -SkillRoot $repoRoot `
            -TargetProject $targetProject `
            -Mode same-provider-subagent `
            -ScopeType WorkingTree `
            -Summary "Smoke-test unified same-provider flow."

        Assert-OutputContains -Output $output -Expected "export: claude reviewer bundle" -Message "Unified same-provider flow did not export the Claude reviewer bundle."
        Assert-OutputContains -Output $output -Expected "normalized_report: skipped" -Message "Unified same-provider flow should skip normalization without raw review."
    }

    Invoke-Checked -Label "unified web flow dry-run" -ScriptBlock {
        $output = & (Join-Path -Path $scriptsRoot -ChildPath "run-external-audit-flow.ps1") `
            -SkillRoot $repoRoot `
            -TargetProject $targetProject `
            -Mode external-web `
            -ScopeType WorkingTree `
            -Summary "Smoke-test unified web flow."

        Assert-OutputContains -Output $output -Expected "paste the packet into the chosen visible web reviewer" -Message "Unified web flow did not emit operator instructions."
        Assert-OutputContains -Output $output -Expected "normalized_report: skipped" -Message "Unified web flow should skip normalization without raw review."
    }

    Invoke-Checked -Label "unified CLI/MCP flow dry-run" -ScriptBlock {
        $output = & (Join-Path -Path $scriptsRoot -ChildPath "run-external-audit-flow.ps1") `
            -SkillRoot $repoRoot `
            -TargetProject $targetProject `
            -Mode external-cli-mcp `
            -ScopeType WorkingTree `
            -Summary "Smoke-test unified CLI/MCP flow."

        Assert-OutputContains -Output $output -Expected "send the packet to the chosen CLI or MCP reviewer" -Message "Unified CLI/MCP flow did not emit operator instructions."
        Assert-OutputContains -Output $output -Expected "normalized_report: skipped" -Message "Unified CLI/MCP flow should skip normalization without raw review."
    }

    Invoke-Checked -Label "unified Codex exec flow dry-run" -ScriptBlock {
        $output = & (Join-Path -Path $scriptsRoot -ChildPath "run-external-audit-flow.ps1") `
            -SkillRoot $repoRoot `
            -TargetProject $targetProject `
            -Mode codex-exec `
            -ScopeType WorkingTree `
            -StartupGateAnswer Y `
            -Summary "Smoke-test unified Codex exec flow."

        Assert-OutputContains -Output $output -Expected "export: codex exec request" -Message "Unified Codex exec flow did not export a Codex request."
        Assert-OutputContains -Output $output -Expected "Codex exec reviewer execution was not performed" -Message "Unified Codex exec flow should preserve request-only boundary."
        Assert-OutputContains -Output $output -Expected "normalized_report: skipped" -Message "Unified Codex exec flow should skip normalization without raw review."
    }

    Invoke-Checked -Label "unified TB2 flow dry-run" -ScriptBlock {
        $output = & (Join-Path -Path $scriptsRoot -ChildPath "run-external-audit-flow.ps1") `
            -SkillRoot $repoRoot `
            -TargetProject $targetProject `
            -Mode tb2-template `
            -ScopeType WorkingTree `
            -Summary "Smoke-test unified TB2 flow."

        Assert-OutputContains -Output $output -Expected "TB2 live reviewer execution was not performed by this skill" -Message "Unified TB2 flow did not preserve template-only boundary."
        Assert-OutputContains -Output $output -Expected "normalized_report: skipped" -Message "Unified TB2 flow should skip normalization without raw review."
    }

    Write-Host "[smoke] all checks passed"
}
finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force
    }
}
