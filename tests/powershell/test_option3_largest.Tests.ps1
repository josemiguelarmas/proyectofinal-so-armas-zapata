#Requires -Version 5.1

. "$PSScriptRoot\test_helper.ps1"

Describe 'Opción 3: Los diez archivos más grandes' {
    It 'Format-HumanSize formatea bytes a unidades IEC correctamente' {
        (Format-HumanSize -Bytes 0) | Should Be '0B'
        (Format-HumanSize -Bytes 1023) | Should Be '1023B'
        (Format-HumanSize -Bytes 1024) | Should Be '1.0KiB'
        (Format-HumanSize -Bytes 1572864) | Should Be '1.5MiB'
        (Format-HumanSize -Bytes 2147483648) | Should Be '2.0GiB'
    }

    It 'Resolve-SearchPath normaliza letras de unidad C y C: hacia C:\' {
        (Resolve-SearchPath -InputPath 'C') | Should Be 'C:\'
        (Resolve-SearchPath -InputPath 'C:') | Should Be 'C:\'
    }

    It 'reporta error en selección inválida, ruta manual vacía, unidad inexistente, ruta inexistente o archivo regular' {
        $res = Invoke-ToolProcess -InputLines @('3', '', '', '3', 'x', '', '3', '08', '', '3', 'm', '', '', '3', 'm', 'Z:', '', '3', 'm', 'C:\ruta_que_no_existe_12345', '', '3', 'm', $script:TOOL_PATH, '', '0')
        $res.ExitCode | Should Be 0
        ($res.Stderr -match "ERROR: opción no válida: ''\.") | Should Be $true
        ($res.Stderr -match "ERROR: opción no válida: 'x'\.") | Should Be $true
        ($res.Stderr -match "ERROR: opción no válida: '08'\.") | Should Be $true
        ($res.Stderr -match 'ERROR: no se ingresó ninguna ruta\.') | Should Be $true
        ($res.Stderr -match "ERROR: la unidad 'Z:' no existe o no está montada\.") | Should Be $true
        ($res.Stderr -match "ERROR: 'C:\\ruta_que_no_existe_12345' no existe\.") | Should Be $true
        ($res.Stderr -match 'no es un directorio ni una unidad de disco\.') | Should Be $true
    }

    It 'permite cancelar la selección con c sin buscar nada' {
        $res = Invoke-ToolProcess -InputLines @('3', 'c', '', '0')
        $res.ExitCode | Should Be 0
        ($res.Stdout -match 'Operación cancelada\.') | Should Be $true
        ($res.Stdout -notmatch 'Buscando en:') | Should Be $true
    }

    It 'muestra unidades disponibles y permite seleccionar una con Mock de Get-SearchLogicalDisks' {
        Mock Get-SearchLogicalDisks {
            return ,@([PSCustomObject]@{ DeviceID = 'C:'; FileSystem = 'NTFS'; Size = 104857600; VolumeName = 'Sistema' })
        }
        Mock Read-UserInput { return '1' }
        $selected = Select-SearchPath
        $selected | Should Be 'C:\'
    }

    It 'muestra como máximo los 10 archivos más grandes en orden descendente con su ruta completa' {
        $tmpDir = New-TestTempDir -Prefix 'qa_opt3_'
        try {
            $subDir = Join-Path $tmpDir 'sub carpeta con espacios'
            $null = New-Item -ItemType Directory -Path $subDir -Force
            for ($i = 1; $i -le 12; $i++) {
                $filePath = Join-Path $subDir ("archivo_{0:D2}.bin" -f $i)
                $size = $i * 100
                [System.IO.File]::WriteAllBytes($filePath, (New-Object byte[] $size))
            }

            $res = Invoke-ToolProcess -InputLines @('3', 'm', $tmpDir, '', '0')
            $res.ExitCode | Should Be 0
            ($res.Stdout -match '1\s+1200\s+1\.2KiB\s+.*archivo_12\.bin') | Should Be $true
            ($res.Stdout -match '10\s+300\s+300B\s+.*archivo_03\.bin') | Should Be $true
            ($res.Stdout -notmatch 'archivo_02\.bin') | Should Be $true
            ($res.Stdout -notmatch 'archivo_01\.bin') | Should Be $true
        } finally {
            Remove-TestTempDir -DirPath $tmpDir
        }
    }

    It 'informa cuando un directorio no contiene archivos regulares' {
        $emptyDir = New-TestTempDir -Prefix 'qa_opt3_empty_'
        try {
            $res = Invoke-ToolProcess -InputLines @('3', 'm', $emptyDir, '', '0')
            $res.ExitCode | Should Be 0
            ($res.Stdout -match 'No se encontraron archivos regulares en') | Should Be $true
        } finally {
            Remove-TestTempDir -DirPath $emptyDir
        }
    }

    It 'muestra solo los existentes cuando hay menos de 10, ignora directorios, incluye archivo vacío y busca en subdirectorios profundos' {
        $tmpDir = New-TestTempDir -Prefix 'qa_opt3_misc_'
        try {
            $deepDir = Join-Path $tmpDir 'a\b\c\d'
            $null = New-Item -ItemType Directory -Path $deepDir -Force
            [System.IO.File]::WriteAllBytes((Join-Path $deepDir 'hondo.bin'), (New-Object byte[] 999))
            [System.IO.File]::WriteAllBytes((Join-Path $tmpDir 'vacio.bin'), [byte[]]@())
            [System.IO.File]::WriteAllBytes((Join-Path $tmpDir "especial `$ñ'.txt"), (New-Object byte[] 300))

            $res = Invoke-ToolProcess -InputLines @('3', 'm', $tmpDir, '', '0')
            $res.ExitCode | Should Be 0
            ($res.Stdout -match 'Nota: no es la raíz de la unidad') | Should Be $true
            ($res.Stdout -match '1\s+999\s+999B\s+.*hondo\.bin') | Should Be $true
            ($res.Stdout -match "2\s+300\s+300B\s+.*especial \`$ñ'\.txt") | Should Be $true
            ($res.Stdout -match '3\s+0\s+0B\s+.*vacio\.bin') | Should Be $true
            ($res.Stdout -notmatch '4\s+') | Should Be $true
        } finally {
            Remove-TestTempDir -DirPath $tmpDir
        }
    }

    It 'ruta relativa produce rutas absolutas en los resultados' {
        $tmpDir = New-TestTempDir -Prefix 'qa_opt3_rel_'
        $prevLoc = Get-Location
        try {
            $sub = Join-Path $tmpDir 'rel'
            $null = New-Item -ItemType Directory -Path $sub -Force
            [System.IO.File]::WriteAllBytes((Join-Path $sub 'x.bin'), (New-Object byte[] 10))
            Set-Location -LiteralPath $tmpDir
            (Resolve-SearchPath -InputPath 'rel') | Should Be $sub
        } finally {
            Set-Location -LiteralPath $prevLoc
            Remove-TestTempDir -DirPath $tmpDir
        }
    }
}
