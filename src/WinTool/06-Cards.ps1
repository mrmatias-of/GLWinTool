function New-AppCard {
    param([object]$App)

    $border = [System.Windows.Controls.Border]::new()
    $border.Margin = "4"
    $border.Padding = "8"
    $border.Width = 255
    $border.MinHeight = 68
    $border.BorderBrush = "#CBD5E1"
    $border.BorderThickness = "1"
    $border.CornerRadius = "12"
    $border.Background = "#FFFFFF"

    $grid = [System.Windows.Controls.Grid]::new()
    $grid.ColumnDefinitions.Add([System.Windows.Controls.ColumnDefinition]::new())
    $checkColumn = [System.Windows.Controls.ColumnDefinition]::new()
    $checkColumn.Width = "Auto"
    $grid.ColumnDefinitions.Add($checkColumn)

    $row = [System.Windows.Controls.StackPanel]::new()
    $row.Orientation = "Horizontal"
    $row.Children.Add((New-AppIcon -App $App)) | Out-Null

    $stack = [System.Windows.Controls.StackPanel]::new()
    $name = [System.Windows.Controls.TextBlock]::new()
    $name.Text = $App.name
    $name.FontWeight = "SemiBold"
    $name.Foreground = "#0F172A"
    $name.TextWrapping = "Wrap"

    $desc = [System.Windows.Controls.TextBlock]::new()
    $desc.Text = $App.category
    $desc.Foreground = "#475569"
    $desc.Margin = "0,3,0,0"
    $desc.FontSize = 11
    $desc.TextWrapping = "Wrap"

    $id = [System.Windows.Controls.TextBlock]::new()
    $id.Text = $App.id
    $id.Foreground = "#64748B"
    $id.Margin = "0,3,0,0"
    $id.FontSize = 10
    $id.FontFamily = "Consolas"

    $stack.Children.Add($name) | Out-Null
    $stack.Children.Add($desc) | Out-Null
    $stack.Children.Add($id) | Out-Null
    $row.Children.Add($stack) | Out-Null
    [System.Windows.Controls.Grid]::SetColumn($row, 0)
    $grid.Children.Add($row) | Out-Null

    $checkbox = [System.Windows.Controls.CheckBox]::new()
    $checkbox.VerticalAlignment = "Center"
    $checkbox.Margin = "6,0,0,0"
    $checkbox.ToolTip = "Selecionar $($App.name)"
    $checkbox.Tag = $App
    $checkbox.IsChecked = $script:SelectedAppIds.Contains($App.id)
    $checkbox.Add_Checked({ Set-AppSelection -App $this.Tag -Selected $true })
    $checkbox.Add_Unchecked({ Set-AppSelection -App $this.Tag -Selected $false })
    [System.Windows.Controls.Grid]::SetColumn($checkbox, 1)
    $grid.Children.Add($checkbox) | Out-Null

    $border.Child = $grid
    $border.Tag = $checkbox
    return $border
}

function New-InfoCard {
    param(
        [string]$Title,
        [string]$Body,
        [string]$Icon,
        [string]$Accent = "#2563EB"
    )

    $card = [System.Windows.Controls.Border]::new()
    $card.Margin = "4"
    $card.Padding = "9"
    $card.Width = 255
    $card.MinHeight = 84
    $card.BorderBrush = "#CBD5E1"
    $card.BorderThickness = "1"
    $card.CornerRadius = "12"
    $card.Background = "#FFFFFF"

    $row = [System.Windows.Controls.StackPanel]::new()
    $row.Orientation = "Horizontal"
    $row.Children.Add((New-IconBadge -Text $Icon -Accent $Accent -Size 34)) | Out-Null

    $stack = [System.Windows.Controls.StackPanel]::new()
    $titleBlock = [System.Windows.Controls.TextBlock]::new()
    $titleBlock.Text = $Title
    $titleBlock.FontWeight = "SemiBold"
    $titleBlock.FontSize = 14
    $titleBlock.Foreground = "#0F172A"

    $bodyBlock = [System.Windows.Controls.TextBlock]::new()
    $bodyBlock.Text = $Body
    $bodyBlock.Foreground = "#475569"
    $bodyBlock.Margin = "0,4,0,0"
    $bodyBlock.TextWrapping = "Wrap"
    $bodyBlock.FontSize = 11
    $bodyBlock.MaxWidth = 182

    $stack.Children.Add($titleBlock) | Out-Null
    $stack.Children.Add($bodyBlock) | Out-Null
    $row.Children.Add($stack) | Out-Null
    $card.Child = $row
    return $card
}

function New-ActionCard {
    param(
        [string]$Title,
        [string]$Body,
        [string]$ButtonText,
        [scriptblock]$ClickAction,
        [string]$Icon = "OK",
        [string]$Accent = "#2563EB"
    )

    $card = New-InfoCard -Title $Title -Body $Body -Icon $Icon -Accent $Accent
    $row = [System.Windows.Controls.StackPanel]$card.Child
    $stack = [System.Windows.Controls.StackPanel]$row.Children[1]

    $button = [System.Windows.Controls.Button]::new()
    $button.Content = $ButtonText
    $button.Height = 28
    $button.Margin = "0,8,0,0"
    $button.FontSize = 11
    $button.Tag = $ClickAction
    $button.Add_Click({
        if ($this.Tag) {
            & ([scriptblock]$this.Tag)
        }
    })
    $stack.Children.Add($button) | Out-Null
    return $card
}

function New-ActionBar {
    param([object[]]$Actions)

    $bar = [System.Windows.Controls.WrapPanel]::new()
    $bar.Margin = "4,0,4,8"
    foreach ($action in $Actions) {
        $button = [System.Windows.Controls.Button]::new()
        $button.Content = $action.Label
        $button.Height = 31
        $button.MinWidth = 128
        $button.Margin = "0,0,7,6"
        $button.Tag = $action.Action
        if ($action.Primary) {
            $button.Background = "#0F172A"
            $button.Foreground = "#FFFFFF"
            $button.BorderBrush = "#22D3EE"
        }
        $button.Add_Click({
            if ($this.Tag) {
                & ([scriptblock]$this.Tag)
            }
        })
        $bar.Children.Add($button) | Out-Null
    }
    return $bar
}

function New-TweakCard {
    param([object]$Tweak)

    $checkbox = [System.Windows.Controls.CheckBox]::new()
    $checkbox.Margin = "0,2,0,2"
    $checkbox.FontSize = 12
    $checkbox.Foreground = "#0F172A"
    $checkbox.Content = if ($Tweak.safe) { "$($Tweak.name)" } else { "$($Tweak.name) - planejado" }
    $checkbox.Tag = $Tweak
    $checkbox.IsEnabled = [bool]$Tweak.safe
    $checkbox.IsChecked = $script:SelectedTweakNames.Contains($Tweak.name)
    $checkbox.ToolTip = "$($Tweak.description)`nEscopo: $($Tweak.scope)"
    $checkbox.Add_Checked({ Set-TweakSelection -Tweak $this.Tag -Selected $true })
    $checkbox.Add_Unchecked({ Set-TweakSelection -Tweak $this.Tag -Selected $false })
    $script:TweakCheckboxes.Add($checkbox) | Out-Null
    return $checkbox
}

function New-AppxRow {
    param([object]$Appx)

    $name = if ($Appx.name) { $Appx.name } else { $Appx.Name }
    $package = if ($Appx.package) { $Appx.package } else { $Appx.Package }
    $description = if ($Appx.description) { $Appx.description } else { $Appx.Description }
    $safe = if ($null -ne $Appx.safe) { $Appx.safe } else { $Appx.Safe }

    $checkbox = [System.Windows.Controls.CheckBox]::new()
    $checkbox.Margin = "0,3,0,3"
    $checkbox.FontSize = 12
    $checkbox.Foreground = "#0F172A"
    $checkbox.Content = if ($safe) { "$name" } else { "$name - bloqueado" }
    $checkbox.Tag = $Appx
    $checkbox.IsEnabled = [bool]$safe
    $checkbox.IsChecked = $script:SelectedAppxNames.Contains($package)
    $checkbox.ToolTip = "$description`nPacote: $package"
    $checkbox.Add_Checked({ Set-AppxSelection -Appx $this.Tag -Selected $true })
    $checkbox.Add_Unchecked({ Set-AppxSelection -Appx $this.Tag -Selected $false })
    return $checkbox
}

function New-SectionHeader {
    param(
        [string]$Title,
        [string]$Subtitle = ""
    )

    $outer = [System.Windows.Controls.Border]::new()
    $outer.Width = 900
    $outer.Margin = "4,8,4,5"
    $outer.Padding = "10,6"
    $outer.CornerRadius = "10"
    $outer.Background = "#E0E7FF"
    $outer.BorderBrush = "#C7D2FE"
    $outer.BorderThickness = "1"

    $panel = [System.Windows.Controls.StackPanel]::new()

    $titleBlock = [System.Windows.Controls.TextBlock]::new()
    $titleBlock.Text = $Title
    $titleBlock.FontSize = 14
    $titleBlock.FontWeight = "SemiBold"
    $titleBlock.Foreground = "#0F172A"
    $panel.Children.Add($titleBlock) | Out-Null

    if ($Subtitle) {
        $subtitleBlock = [System.Windows.Controls.TextBlock]::new()
        $subtitleBlock.Text = $Subtitle
        $subtitleBlock.FontSize = 12
        $subtitleBlock.Foreground = "#64748B"
        $subtitleBlock.Margin = "0,3,0,0"
        $panel.Children.Add($subtitleBlock) | Out-Null
    }

    $outer.Child = $panel
    return $outer
}

