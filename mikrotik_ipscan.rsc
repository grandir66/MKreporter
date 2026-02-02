# ============================================================================
# MikroTik IP-Scan Script v1
# Script separato per IP-Scan schedulabile indipendentemente
# ============================================================================

# IDENTIFICAZIONE CLIENTE
:global codCli "00000"
:global nomeCli "ClientName"

# SERVER REMOTO
:global sftpServer "YOUR_SFTP_SERVER"
:global sftpPort "22"
:global sftpUser "YOUR_USERNAME"
:global sftpPassword "YOUR_PASSWORD"
:global sftpPath "/path/to/backup/folder"

# OPZIONI IP-SCAN
:global ipScanDuration "30s"

# ============================================================================
:global deviceName [/system identity get name]
:global dateRaw [/system clock get date]
:global timeRaw [/system clock get time]

# Calcola giorno della settimana
:global dayOfWeek ""

:local dateStr $dateRaw
:local year 0
:local month 0
:local day 0

# Rileva formato data (può essere "feb/02/2026" o "2026-02-02")
:if ([:pick $dateStr 4 5] = "-") do={
    # Formato ISO: 2026-02-02
    :set year [:tonum [:pick $dateStr 0 4]]
    :set month [:tonum [:pick $dateStr 5 7]]
    :set day [:tonum [:pick $dateStr 8 10]]
} else={
    # Formato vecchio: feb/02/2026
    :local monthNames "jan,feb,mar,apr,may,jun,jul,aug,sep,oct,nov,dec"
    :local monthStr [:pick $dateStr 0 3]
    :local idx 0
    :foreach m in=[:toarray $monthNames] do={
        :set idx ($idx + 1)
        :if ($m = $monthStr) do={:set month $idx}
    }
    :set day [:tonum [:pick $dateStr 4 6]]
    :set year [:tonum [:pick $dateStr 7 11]]
}

# Algoritmo Zeller per calcolare giorno settimana
:if ($month < 3) do={
    :set month ($month + 12)
    :set year ($year - 1)
}
:local k ($year % 100)
:local j ($year / 100)
:local h (($day + ((13 * ($month + 1)) / 5) + $k + ($k / 4) + ($j / 4) + (5 * $j)) % 7)

# h: 0=sab, 1=dom, 2=lun, 3=mar, 4=mer, 5=gio, 6=ven
:local giorni [:toarray "sab,dom,lun,mar,mer,gio,ven"]
:set dayOfWeek [:pick $giorni $h]

:log info "Data: $dateRaw -> $dayOfWeek"

# Nome file: CodCli_NomeCli_DeviceName_GiornoSettimana
:global baseName ($codCli . "_" . $nomeCli . "_" . $deviceName . "_" . $dayOfWeek)
:global ipScanFile ($baseName . "_ipscan.txt")

:log info "=== Avvio IP-Scan - $baseName ==="

# ============================================================================
# IP-SCAN
# ============================================================================

# Raccogli tutte le network dalle interfacce
:local networks [:toarray ""]
:foreach addr in=[/ip address find] do={
    :local netAddr [/ip address get $addr network]
    :if ([:len $netAddr] > 0) do={
        :set networks ($networks, $netAddr)
    }
}

# Intestazione file scan
:local scanResult "================================================================================\r\nIP-SCAN REPORT\r\n================================================================================\r\nDevice: $deviceName\r\nData: $dateRaw $timeRaw\r\nDurata scan per network: $ipScanDuration\r\n================================================================================\r\n\r\n"

# Esegui scan per ogni network unica
:foreach net in=$networks do={
    :log info "Scanning network: $net/24"
    :set scanResult ($scanResult . "\r\n--- Network: $net/24 ---\r\n")
    :set scanResult ($scanResult . "IP Address          MAC Address         DNS Name            SNMP/NetBIOS\r\n")
    :set scanResult ($scanResult . "----------          -----------         --------            ------------\r\n")

    :do {
        :local scanData [/tool ip-scan address-range="$net/24" duration=$ipScanDuration as-value]
        :foreach host in=$scanData do={
            :local ip ($host->"address")
            :local mac ($host->"mac-address")
            :local dns ($host->"dns")
            :local snmp ($host->"snmp")
            :local netbios ($host->"netbios")

            :if ([:len $ip] = 0) do={:set ip "N/A"}
            :if ([:len $mac] = 0) do={:set mac "N/A"}
            :if ([:len $dns] = 0) do={:set dns ""}
            :if ([:len $snmp] = 0 && [:len $netbios] = 0) do={
                :set snmp ""
            } else={
                :if ([:len $snmp] > 0 && [:len $netbios] > 0) do={
                    :set snmp ($snmp . "/" . $netbios)
                } else={
                    :if ([:len $netbios] > 0) do={:set snmp $netbios}
                }
            }

            :set scanResult ($scanResult . "$ip\t$mac\t$dns\t$snmp\r\n")
        }
    } on-error={
        :set scanResult ($scanResult . "Errore durante la scansione di questa network\r\n")
        :log warning "Errore ip-scan per $net"
    }
}

:set scanResult ($scanResult . "\r\n================================================================================\r\nEND OF IP-SCAN REPORT\r\n================================================================================\r\n")

# Salva file
:log info "Salvataggio file: $ipScanFile"
/file print file=($baseName . "_ipscan") where name="zzzzz_nothing_zzzzz"
:delay 1s
/file set [find name="$ipScanFile"] contents=$scanResult
:log info "IP-Scan salvato: $ipScanFile"

# ============================================================================
# UPLOAD SFTP
# ============================================================================
:delay 2s
:log info "Upload $ipScanFile..."
:global uploadOK false

:local urlIpScan ("sftp://" . $sftpUser . ":" . $sftpPassword . "@" . $sftpServer . ":" . $sftpPort . "/" . $sftpPath . "/" . $ipScanFile)
:do {
    /tool fetch upload=yes url=$urlIpScan src-path=$ipScanFile mode=sftp
    :set uploadOK true
    :log info "OK: $ipScanFile caricato"
} on-error={
    :log error "ERRORE upload $ipScanFile"
}

# Riepilogo
:if ($uploadOK) do={
    :log info "=== IP-SCAN COMPLETATO CON SUCCESSO ==="
} else={
    :log error "=== IP-SCAN COMPLETATO CON ERRORI ==="
}

# Cleanup variabili globali
:set codCli
:set nomeCli
:set sftpServer
:set sftpUser
:set sftpPassword
:set sftpPath
:set sftpPort
:set ipScanDuration
:set deviceName
:set dateRaw
:set timeRaw
:set dayOfWeek
:set baseName
:set ipScanFile
:set uploadOK
