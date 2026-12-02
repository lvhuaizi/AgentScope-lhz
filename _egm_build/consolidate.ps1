param(
    [string]$DocsRoot = 'd:\AAA\技术选型\MinerU\AgentScope\_egm_docs',
    [string]$OutFile = 'd:\AAA\技术选型\MinerU\AgentScope\AgentScope-EGM-开发手册.md'
)

$parts = @(
    @{ File = 'README.md';                 Anchor = 'part-intro';              Title = 'Part 0 · 使用说明与术语' },
    @{ File = '00-repo-map.md';            Anchor = 'part-repo-map';           Title = 'Part 1 · 仓库全景' },
    @{ File = 'manual\00-quickstart.md';   Anchor = 'part-quickstart';         Title = 'Part 2 · 最小可运行骨架' },
    @{ File = 'manual\01-agent-loop.md';   Anchor = 'part-agent';              Title = 'Part 3 · Agent 与 ReAct 循环' },
    @{ File = 'manual\02-middleware.md';   Anchor = 'part-middleware';         Title = 'Part 4 · 中间件' },
    @{ File = 'manual\03-skill.md';        Anchor = 'part-skill';              Title = 'Part 5 · Skill' },
    @{ File = 'manual\04-mcp.md';          Anchor = 'part-mcp';                Title = 'Part 6 · MCP' },
    @{ File = 'contracts\agent.md';        Anchor = 'part-contract-agent';     Title = 'Part 7 · 契约：agent' },
    @{ File = 'contracts\middleware.md';   Anchor = 'part-contract-middleware';Title = 'Part 8 · 契约：middleware' },
    @{ File = 'contracts\skill.md';        Anchor = 'part-contract-skill';     Title = 'Part 9 · 契约：skill' },
    @{ File = 'contracts\mcp.md';          Anchor = 'part-contract-mcp';       Title = 'Part 10 · 契约：mcp' },
    @{ File = 'reviews\pilot-review.md';   Anchor = 'part-review';             Title = 'Part 11 · Goldfish 评审报告' }
)

$mdMap = @{
    'README.md'                      = '#part-intro'
    '00-repo-map.md'                 = '#part-repo-map'
    'manual/00-quickstart.md'        = '#part-quickstart'
    'manual/01-agent-loop.md'        = '#part-agent'
    'manual/02-middleware.md'        = '#part-middleware'
    'manual/03-skill.md'             = '#part-skill'
    'manual/04-mcp.md'               = '#part-mcp'
    'contracts/agent.md'             = '#part-contract-agent'
    'contracts/middleware.md'        = '#part-contract-middleware'
    'contracts/skill.md'             = '#part-contract-skill'
    'contracts/mcp.md'               = '#part-contract-mcp'
    'reviews/pilot-review.md'        = '#part-review'
}

function Convert-ConsolidatedLinks {
    param([string]$Text)

    # Source links: the consolidated file lives at AgentScope/ root.
    $Text = $Text.Replace('](../../agentscope/', '](agentscope/')
    $Text = $Text.Replace('](../agentscope/', '](agentscope/')

    # Internal split-document links -> anchors in this file.
    foreach ($path in $mdMap.Keys) {
        $anchor = $mdMap[$path]
        $Text = $Text.Replace("]($path)", "]($anchor)")
        $Text = $Text.Replace("](../$path)", "]($anchor)")
    }

    # Directory links used by the index.
    $Text = $Text.Replace('](manual/)', '](#part-quickstart)')
    $Text = $Text.Replace('](../manual/)', '](#part-quickstart)')
    $Text = $Text.Replace('](contracts/)', '](#part-contract-agent)')
    $Text = $Text.Replace('](../contracts/)', '](#part-contract-agent)')
    $Text = $Text.Replace('](reviews/)', '](#part-review)')
    $Text = $Text.Replace('](../reviews/)', '](#part-review)')

    return $Text
}

$sb = [System.Text.StringBuilder]::new()
[void]$sb.AppendLine('# AgentScope EGM 开发手册（Pilot 合集）')
[void]$sb.AppendLine()
[void]$sb.AppendLine('> 生成日期：2026-12-02。')
[void]$sb.AppendLine('> 本文由 `_egm_docs/` 下的 12 个分册合并而成；分册版本保留用于按模块维护。')
[void]$sb.AppendLine('> 源码链接相对于本文件（`AgentScope/` 根目录）；行号基于当前工作区快照，可能随上游更新漂移。')
[void]$sb.AppendLine()
[void]$sb.AppendLine('## 目录')
[void]$sb.AppendLine()
foreach ($p in $parts) {
    [void]$sb.AppendLine("- [$($p.Title)](#$($p.Anchor))")
}
[void]$sb.AppendLine()

foreach ($p in $parts) {
    $path = Join-Path $DocsRoot $p.File
    $content = Get-Content -Raw -Encoding UTF8 $path
    $content = Convert-ConsolidatedLinks $content

    [void]$sb.AppendLine("<a id=`"$($p.Anchor)`"></a>")
    [void]$sb.AppendLine()
    [void]$sb.AppendLine("## $($p.Title)")
    [void]$sb.AppendLine()

    $lines = $content -split "`r?`n"
    $inFence = $false
    $h1Skipped = $false
    foreach ($line in $lines) {
        if ($line -match '^\s*(```|~~~)') {
            $inFence = -not $inFence
            [void]$sb.AppendLine($line)
            continue
        }
        if (-not $inFence -and $line -match '^(#{1,6})\s+(.*)$') {
            $level = $Matches[1].Length
            $title = $Matches[2]
            if (-not $h1Skipped -and $level -eq 1) {
                $h1Skipped = $true
                continue
            }
            if ($level -lt 6) {
                $line = ('#' * ($level + 1)) + ' ' + $title
            }
        }
        [void]$sb.AppendLine($line)
    }
    [void]$sb.AppendLine()
}

Set-Content -Path $OutFile -Value $sb.ToString() -Encoding UTF8
Write-Output "Wrote $OutFile"
Write-Output "Lines: $((Get-Content $OutFile).Count)"
