param([string]$deps,[string]$work,[string]$out)
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$framework=Join-Path $deps 'framework/build/.NETFramework/v4.8'
$web=Join-Path $deps 'webview/lib/net462'
$srcFiles=Get-ChildItem -File -Path (Join-Path $root 'windows') -Filter '*.cs' | Sort-Object Name
$src=[Microsoft.CodeAnalysis.SyntaxTree[]]@($srcFiles | ForEach-Object {
   [Microsoft.CodeAnalysis.CSharp.CSharpSyntaxTree]::ParseText([IO.File]::ReadAllText($_.FullName),$null,$_.Name,[Text.Encoding]::UTF8)
})
$libs=@('mscorlib','System','System.Core','System.Windows.Forms','System.Drawing','System.Web','System.IO.Compression','System.Web.Extensions','System.Runtime.Serialization','System.Xml') | ForEach-Object {Join-Path $framework ($_+'.dll')}
$libs+=@('Microsoft.Web.WebView2.Core','Microsoft.Web.WebView2.WinForms') | ForEach-Object {Join-Path $web ($_+'.dll')}
$refs=[Microsoft.CodeAnalysis.MetadataReference[]]@($libs | ForEach-Object { [Microsoft.CodeAnalysis.MetadataReference]::CreateFromFile($_) })
$settings=([Microsoft.CodeAnalysis.CSharp.CSharpCompilationOptions]::new([Microsoft.CodeAnalysis.OutputKind]::WindowsApplication)).WithOptimizationLevel([Microsoft.CodeAnalysis.OptimizationLevel]::Release).WithPlatform([Microsoft.CodeAnalysis.Platform]::X64).WithDeterministic($true)
$program=[Microsoft.CodeAnalysis.CSharp.CSharpCompilation]::Create('Instinct',$src,$refs,$settings)
$fail=$false
foreach($issue in $program.GetDiagnostics()) { if($issue.Severity.ToString() -in @('Warning','Error')){Write-Host $issue.ToString();if($issue.Severity.ToString() -eq 'Error'){$fail=$true}} }
if($fail){throw 'Compilation failed.'}
$icon=[IO.File]::OpenRead((Join-Path $root 'assets/icon.ico'))
$manifest=[IO.File]::OpenRead((Join-Path $root 'windows/App.manifest'))
$native=$program.CreateDefaultWin32Resources($true,$false,$manifest,$icon)
$viewPath=Join-Path $work 'card.html'
$bookPath=Join-Path $work 'book.json'
$definitionPath=Join-Path $root 'tools/clients.json'
$resources=[Microsoft.CodeAnalysis.ResourceDescription[]]@(
    [Microsoft.CodeAnalysis.ResourceDescription]::new('card.html',[Func[IO.Stream]]{return [IO.File]::OpenRead($viewPath)},$true)
    [Microsoft.CodeAnalysis.ResourceDescription]::new('book.json',[Func[IO.Stream]]{return [IO.File]::OpenRead($bookPath)},$true),
    [Microsoft.CodeAnalysis.ResourceDescription]::new('clients.json',[Func[IO.Stream]]{return [IO.File]::OpenRead($definitionPath)},$true)
)
$destination=[IO.File]::Create($out)
try{
 $result=$program.Emit($destination,$null,$null,$native,$resources)
 foreach($issue in $result.Diagnostics) {if($issue.Severity.ToString() -ne 'Hidden'){Write-Host $issue.ToString()}}
 if(!$result.Success){throw 'Emit failed.'}
}finally{$destination.Dispose();$icon.Dispose();$manifest.Dispose();$native.Dispose()}
Write-Host 'Win64 client compiled.'
