function Build-Ui {
    $xaml = @"
#include ui/MainWindow.xaml
"@

    $reader = [System.Xml.XmlReader]::Create([System.IO.StringReader]$xaml)
    return [Windows.Markup.XamlReader]::Load($reader)
}

