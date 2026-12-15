Set WshShell = CreateObject("WScript.Shell")
Set clickFso = CreateObject("Scripting.FileSystemObject")

Dim tempDir
tempDir = WshShell.ExpandEnvironmentStrings("%TEMP%")

' --- Compilar roborpa_ocr.exe ---
Dim ocrExe, ocrCsFile, ocrCsc
ocrExe = tempDir & "\roborpa_ocr.exe"

' Deletar versao antiga para forcar recompilacao
If clickFso.FileExists(ocrExe) Then clickFso.DeleteFile ocrExe

ocrCsc = WshShell.ExpandEnvironmentStrings("%SystemRoot%") & "\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
If Not clickFso.FileExists(ocrCsc) Then
  ocrCsc = WshShell.ExpandEnvironmentStrings("%SystemRoot%") & "\Microsoft.NET\Framework\v4.0.30319\csc.exe"
End If

If Not clickFso.FileExists(ocrCsc) Then
  MsgBox "csc.exe nao encontrado!", 48, "Erro"
  WScript.Quit
End If

ocrCsFile = tempDir & "\roborpa_ocr.cs"
Dim ocrWinMd, ocrRuntimeDll, ocrNetDir, ocrExtraRefs, ocrRefName, ocrRefPath, ocrRefsInfo
ocrNetDir = clickFso.GetParentFolderName(ocrCsc)
ocrWinMd = WshShell.ExpandEnvironmentStrings("%SystemRoot%") & "\System32\WinMetadata"
ocrRuntimeDll = ocrNetDir & "\System.Runtime.WindowsRuntime.dll"
ocrExtraRefs = ""
ocrRefsInfo = ""
For Each ocrRefName In Array("System.Runtime", "System.Threading.Tasks", "System.Runtime.InteropServices.WindowsRuntime")
  ocrRefPath = RoboFindRef(ocrRefName)
  If ocrRefPath <> "" Then
    ocrExtraRefs = ocrExtraRefs & " /r:""" & ocrRefPath & """"
    ocrRefsInfo = ocrRefsInfo & vbCrLf & "  OK: " & ocrRefPath
  Else
    ocrRefsInfo = ocrRefsInfo & vbCrLf & "  NAO ENCONTRADO: " & ocrRefName & ".dll"
  End If
Next

' Verificar se arquivos de referencia existem
Dim missing
missing = ""
If Not clickFso.FileExists(ocrRuntimeDll) Then missing = missing & vbCrLf & "  " & ocrRuntimeDll
If Not clickFso.FileExists(ocrWinMd & "\Windows.Foundation.winmd") Then missing = missing & vbCrLf & "  " & ocrWinMd & "\Windows.Foundation.winmd"
If Not clickFso.FileExists(ocrWinMd & "\Windows.Graphics.winmd") Then missing = missing & vbCrLf & "  " & ocrWinMd & "\Windows.Graphics.winmd"
If Not clickFso.FileExists(ocrWinMd & "\Windows.Media.winmd") Then missing = missing & vbCrLf & "  " & ocrWinMd & "\Windows.Media.winmd"
If Not clickFso.FileExists(ocrWinMd & "\Windows.Storage.winmd") Then missing = missing & vbCrLf & "  " & ocrWinMd & "\Windows.Storage.winmd"

If missing <> "" Then
  MsgBox "Arquivos de referencia NAO encontrados:" & missing & vbCrLf & vbCrLf & "Facades:" & ocrRefsInfo, 48, "Aviso"
Else
  MsgBox "Referencias WinRT OK." & vbCrLf & vbCrLf & "Facades:" & ocrRefsInfo, 64, "Info"
End If

' Escrever codigo C#
Set ocrW = clickFso.CreateTextFile(ocrCsFile, True)
ocrW.WriteLine "using System;"
ocrW.WriteLine "using System.IO;"
ocrW.WriteLine "using System.Drawing;"
ocrW.WriteLine "using System.Drawing.Imaging;"
ocrW.WriteLine "using System.Windows.Forms;"
ocrW.WriteLine "using Windows.Graphics.Imaging;"
ocrW.WriteLine "using Windows.Media.Ocr;"
ocrW.WriteLine "using Windows.Storage;"
ocrW.WriteLine "class RoboOcr {"
ocrW.WriteLine "  static T Await<T>(Windows.Foundation.IAsyncOperation<T> op) {"
ocrW.WriteLine "    while (op.Status == Windows.Foundation.AsyncStatus.Started) System.Threading.Thread.Sleep(30);"
ocrW.WriteLine "    if (op.Status == Windows.Foundation.AsyncStatus.Error) throw op.ErrorCode;"
ocrW.WriteLine "    return op.GetResults();"
ocrW.WriteLine "  }"
ocrW.WriteLine "  static void Main(string[] a) {"
ocrW.WriteLine "    try {"
ocrW.WriteLine "      string mode = a.Length > 0 ? a[0] : ""fulltext"";"
ocrW.WriteLine "      string searchText = a.Length > 1 ? a[1] : """";"
ocrW.WriteLine "      string outFile = a.Length > 2 ? a[2] : """";"
ocrW.WriteLine "      var bounds = Screen.PrimaryScreen.Bounds;"
ocrW.WriteLine "      using (var bmp = new Bitmap(bounds.Width, bounds.Height)) {"
ocrW.WriteLine "        using (var g = Graphics.FromImage(bmp)) {"
ocrW.WriteLine "          g.CopyFromScreen(bounds.Location, Point.Empty, bounds.Size);"
ocrW.WriteLine "        }"
ocrW.WriteLine "        string tmp = Path.GetTempFileName() + "".bmp"";"
ocrW.WriteLine "        bmp.Save(tmp, ImageFormat.Bmp);"
ocrW.WriteLine "        var sf = Await(StorageFile.GetFileFromPathAsync(tmp));"
ocrW.WriteLine "        var stream = Await(sf.OpenAsync(FileAccessMode.Read));"
ocrW.WriteLine "        var decoder = Await(BitmapDecoder.CreateAsync(stream));"
ocrW.WriteLine "        var sbmp = Await(decoder.GetSoftwareBitmapAsync());"
ocrW.WriteLine "        var engine = OcrEngine.TryCreateFromUserProfileLanguages();"
ocrW.WriteLine "        var result = Await(engine.RecognizeAsync(sbmp));"
ocrW.WriteLine "        stream.Dispose();"
ocrW.WriteLine "        try { File.Delete(tmp); } catch {}"
ocrW.WriteLine "        if (mode == ""fulltext"") {"
ocrW.WriteLine "          string txt = result.Text ?? """";"
ocrW.WriteLine "          if (outFile != """") File.WriteAllText(outFile, txt);"
ocrW.WriteLine "          else Console.Write(txt);"
ocrW.WriteLine "        } else if (mode == ""find"") {"
ocrW.WriteLine "          string sl = searchText.ToLower();"
ocrW.WriteLine "          bool found = false;"
ocrW.WriteLine "          foreach (var line in result.Lines) {"
ocrW.WriteLine "            string lt = line.Text.ToLower();"
ocrW.WriteLine "            if (!lt.Contains(sl)) continue;"
ocrW.WriteLine "            var words = line.Words;"
ocrW.WriteLine "            for (int i = 0; i < words.Count; i++) {"
ocrW.WriteLine "              if (words[i].Text.ToLower().Contains(sl)) {"
ocrW.WriteLine "                var r = words[i].BoundingRect;"
ocrW.WriteLine "                int cx = (int)(r.X + r.Width / 2);"
ocrW.WriteLine "                int cy = (int)(r.Y + r.Height / 2);"
ocrW.WriteLine "                string res = cx + "","" + cy;"
ocrW.WriteLine "                if (outFile != """") File.WriteAllText(outFile, res);"
ocrW.WriteLine "                else Console.Write(res);"
ocrW.WriteLine "                found = true; break;"
ocrW.WriteLine "              }"
ocrW.WriteLine "              string combo = words[i].Text;"
ocrW.WriteLine "              for (int j = i + 1; j < words.Count; j++) {"
ocrW.WriteLine "                combo += "" "" + words[j].Text;"
ocrW.WriteLine "                if (combo.ToLower().Contains(sl)) {"
ocrW.WriteLine "                  var r1 = words[i].BoundingRect;"
ocrW.WriteLine "                  var r2 = words[j].BoundingRect;"
ocrW.WriteLine "                  int cx2 = (int)((r1.X + r2.X + r2.Width) / 2);"
ocrW.WriteLine "                  int cy2 = (int)(r1.Y + r1.Height / 2);"
ocrW.WriteLine "                  string res2 = cx2 + "","" + cy2;"
ocrW.WriteLine "                  if (outFile != """") File.WriteAllText(outFile, res2);"
ocrW.WriteLine "                  else Console.Write(res2);"
ocrW.WriteLine "                  found = true; break;"
ocrW.WriteLine "                }"
ocrW.WriteLine "              }"
ocrW.WriteLine "              if (found) break;"
ocrW.WriteLine "            }"
ocrW.WriteLine "            if (found) break;"
ocrW.WriteLine "          }"
ocrW.WriteLine "          if (!found) {"
ocrW.WriteLine "            if (outFile != """") File.WriteAllText(outFile, ""NOT_FOUND"");"
ocrW.WriteLine "            else Console.Write(""NOT_FOUND"");"
ocrW.WriteLine "          }"
ocrW.WriteLine "        }"
ocrW.WriteLine "      }"
ocrW.WriteLine "    } catch (Exception ex) {"
ocrW.WriteLine "      string ef = a.Length > 2 ? a[2] : """";"
ocrW.WriteLine "      if (ef != """") File.WriteAllText(ef, ""ERROR:"" + ex.Message);"
ocrW.WriteLine "      else Console.Write(""ERROR:"" + ex.Message);"
ocrW.WriteLine "    }"
ocrW.WriteLine "  }"
ocrW.WriteLine "}"
ocrW.Close

' Criar arquivo .bat para compilacao (captura erros melhor)
Dim batFile, compileOut
batFile = tempDir & "\roborpa_compile.bat"
compileOut = tempDir & "\ocr_compile_log.txt"
Set batW = clickFso.CreateTextFile(batFile, True)
batW.WriteLine "@echo off"
batW.WriteLine """" & ocrCsc & """ /nologo /r:System.Drawing.dll /r:System.Windows.Forms.dll /r:""" & ocrRuntimeDll & """ " & ocrExtraRefs & " /r:""" & ocrWinMd & "\Windows.Foundation.winmd"" /r:""" & ocrWinMd & "\Windows.Graphics.winmd"" /r:""" & ocrWinMd & "\Windows.Media.winmd"" /r:""" & ocrWinMd & "\Windows.Storage.winmd"" /out:""" & ocrExe & """ """ & ocrCsFile & """ > """ & compileOut & """ 2>&1"
batW.Close

WshShell.Run """" & batFile & """", 0, True

Dim compileResult
compileResult = ""
If clickFso.FileExists(compileOut) Then
  Set f = clickFso.OpenTextFile(compileOut, 1)
  If Not f.AtEndOfStream Then compileResult = f.ReadAll()
  f.Close
  clickFso.DeleteFile compileOut
End If
If clickFso.FileExists(batFile) Then clickFso.DeleteFile batFile

If clickFso.FileExists(ocrExe) Then
  MsgBox "Compilacao OK!" & vbCrLf & ocrExe & vbCrLf & vbCrLf & "Agora vamos testar o OCR na tela...", 64, "Sucesso"
Else
  ' Mostrar primeiros 1000 chars do erro
  If Len(compileResult) > 1000 Then compileResult = Left(compileResult, 1000) & "..."
  MsgBox "FALHA na compilacao!" & vbCrLf & vbCrLf & "Erros:" & vbCrLf & compileResult, 16, "Erro"
  If clickFso.FileExists(ocrCsFile) Then clickFso.DeleteFile ocrCsFile
  WScript.Quit
End If

If clickFso.FileExists(ocrCsFile) Then clickFso.DeleteFile ocrCsFile

' --- Teste: OCR fulltext ---
Dim ocrOutFile, ocrResult2
ocrOutFile = tempDir & "\ocr_test_out.txt"
WshShell.Run """" & ocrExe & """ fulltext """" """ & ocrOutFile & """", 0, True

ocrResult2 = "(vazio)"
If clickFso.FileExists(ocrOutFile) Then
  Set f2 = clickFso.OpenTextFile(ocrOutFile, 1)
  If Not f2.AtEndOfStream Then ocrResult2 = f2.ReadAll()
  f2.Close
  clickFso.DeleteFile ocrOutFile
End If

If Len(ocrResult2) > 500 Then ocrResult2 = Left(ocrResult2, 500) & "..."
MsgBox "Texto detectado na tela:" & vbCrLf & vbCrLf & ocrResult2, 64, "Resultado OCR"

MsgBox "Teste concluido!", 64, "Fim"

Function RoboFindRef(nm)
  Dim fso, sr, pf, gacDir, sf, v, p
  Set fso = CreateObject("Scripting.FileSystemObject")
  RoboFindRef = ""
  sr = WshShell.ExpandEnvironmentStrings("%SystemRoot%")
  gacDir = sr & "\Microsoft.NET\assembly\GAC_MSIL\" & nm
  If fso.FolderExists(gacDir) Then
    For Each sf In fso.GetFolder(gacDir).SubFolders
      If fso.FileExists(sf.Path & "\" & nm & ".dll") Then
        RoboFindRef = sf.Path & "\" & nm & ".dll"
        Exit Function
      End If
    Next
  End If
  p = clickFso.GetParentFolderName(ocrCsc) & "\Facades\" & nm & ".dll"
  If fso.FileExists(p) Then RoboFindRef = p : Exit Function
  pf = WshShell.ExpandEnvironmentStrings("%ProgramFiles(x86)%")
  For Each v In Array("v4.8.1", "v4.8", "v4.7.2", "v4.7.1", "v4.7", "v4.6.2", "v4.6.1", "v4.6", "v4.5.2", "v4.5.1", "v4.5")
    p = pf & "\Reference Assemblies\Microsoft\Framework\.NETFramework\" & v & "\Facades\" & nm & ".dll"
    If fso.FileExists(p) Then RoboFindRef = p : Exit Function
  Next
End Function
