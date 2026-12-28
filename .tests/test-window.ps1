param([string]$Title)
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$form = [Windows.Forms.Form]::new()
$form.Text = $Title
$form.Size = [Drawing.Size]::new(720,480)
$form.StartPosition = 'CenterScreen'
[Windows.Forms.Application]::Run($form)
