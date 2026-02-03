# ============================================================================
# MikroTik IP-Scan Script v3
# Con deduplicazione e attesa per risoluzioni DNS/NetBIOS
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
:global ipScanDuration 60s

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

:if ([:pick $dateStr 4 5] = "-") do={
    :set year [:tonum [:pick $dateStr 0 4]]
    :set month [:tonum [:pick $dateStr 5 7]]
    :set day [:tonum [:pick $dateStr 8 10]]
} else={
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

:if ($month < 3) do={
    :set month ($month + 12)
    :set year ($year - 1)
}
:local k ($year % 100)
:local j ($year / 100)
:local h (($day + ((13 * ($month + 1)) / 5) + $k + ($k / 4) + ($j / 4) + (5 * $j)) % 7)

:local giorni [:toarray "sab,dom,lun,mar,mer,gio,ven"]
:set dayOfWeek [:pick $giorni $h]

:log info "Data: $dateRaw -> $dayOfWeek"

:global baseName ($codCli . "_" . $nomeCli . "_" . $deviceName . "_" . $dayOfWeek)
:global ipScanFile ($baseName . "_ipscan.txt")

:log info "=== Avvio IP-Scan v3 - $baseName ==="

# ============================================================================
# IP-SCAN CON DEDUPLICAZIONE
# ============================================================================

:local records "================================================================================\r\nIP-SCAN REPORT\r\n================================================================================\r\nDevice: $deviceName\r\nData: $dateRaw $timeRaw\r\nDurata scan per network: $ipScanDuration\r\n================================================================================\r\n\r\n"

:local hostsFound 0

# Array per deduplicazione globale
:global seenIPs [:toarray ""]

# Raccogli tutte le network
:local networks [:toarray ""]
:foreach addr in=[/ip address find] do={
    :local netAddr [/ip address get $addr network]
    :local netMask [/ip address get $addr netmask]
    :if ([:len $netAddr] > 0) do={
        :local cidr 24
        :if ($netMask = "255.255.255.0") do={ :set cidr 24 }
        :if ($netMask = "255.255.0.0") do={ :set cidr 16 }
        :if ($netMask = "255.255.255.128") do={ :set cidr 25 }
        :if ($netMask = "255.255.255.192") do={ :set cidr 26 }
        :if ($netMask = "255.255.255.224") do={ :set cidr 27 }
        :if ($netMask = "255.255.255.240") do={ :set cidr 28 }
        :set networks ($networks, ($netAddr . "/" . $cidr))
    }
}

# Scansiona ogni network
:foreach scanRange in=$networks do={
    :log info "Scanning: $scanRange (duration: $ipScanDuration)"
    :set records ($records . "\r\n--- Network: $scanRange ---\r\n")
    :set records ($records . "IP Address\t\tMAC Address\t\tDNS\t\t\tNetBIOS/SNMP\r\n")
    :set records ($records . "----------\t\t-----------\t\t---\t\t\t------------\r\n")

    :local networkHosts 0

    :do {
        :foreach scan in=[/tool ip-scan address=$scanRange duration=$ipScanDuration as-value] do={
            :local ip ($scan->"address")

            # Controlla se IP gia visto
            :local isDuplicate false
            :foreach seen in=$seenIPs do={
                :if ($seen = $ip) do={ :set isDuplicate true }
            }

            :if (!$isDuplicate) do={
                # Aggiungi IP alla lista dei visti
                :set seenIPs ($seenIPs, $ip)

                :local mac ($scan->"mac-address")
                :local dns ($scan->"dns")
                :local snmp ($scan->"snmp")
                :local netbios ($scan->"netbios")

                # Valori default
                :if ([:len $mac] = 0) do={ :set mac "-" }
                :if ([:len $dns] = 0) do={ :set dns "-" }

                # Combina SNMP e NetBIOS
                :local extra ""
                :if ([:len $netbios] > 0) do={ :set extra $netbios }
                :if ([:len $snmp] > 0) do={
                    :if ([:len $extra] > 0) do={
                        :set extra ($extra . " / " . $snmp)
                    } else={
                        :set extra $snmp
                    }
                }
                :if ([:len $extra] = 0) do={ :set extra "-" }

                :local record ($ip . "\t\t" . $mac . "\t" . $dns . "\t\t" . $extra . "\r\n")
                :set records ($records . $record)
                :set hostsFound ($hostsFound + 1)
                :set networkHosts ($networkHosts + 1)
            }
        }
    } on-error={
        :set records ($records . "Errore scansione network\r\n")
        :log warning "Errore ip-scan per $scanRange"
    }

    :set records ($records . "Hosts in questa network: $networkHosts\r\n")
    :log info "Network $scanRange: $networkHosts hosts trovati"

    # Pausa tra le network per non sovraccaricare
    :delay 5s
}

# Cleanup array globale
:set seenIPs

:set records ($records . "\r\n================================================================================\r\nTOTALE HOSTS: $hostsFound\r\n================================================================================\r\n")

# ============================================================================
# SALVATAGGIO E UPLOAD
# ============================================================================
:global uploadOK false

:if ($hostsFound > 0) do={
    :log info "Trovati $hostsFound hosts unici, salvataggio..."

    /file
    :if ([:len [find name=$ipScanFile]] > 0) do={
        remove [find name=$ipScanFile]
        :delay 1s
    }
    add name=$ipScanFile contents=$records
    :delay 2s

    :log info "File salvato: $ipScanFile"

    :log info "Upload $ipScanFile..."
    :local urlIpScan ("sftp://" . $sftpUser . ":" . $sftpPassword . "@" . $sftpServer . ":" . $sftpPort . "/" . $sftpPath . "/" . $ipScanFile)
    :do {
        /tool fetch upload=yes url=$urlIpScan src-path=$ipScanFile mode=sftp
        :set uploadOK true
        :log info "OK: $ipScanFile caricato"
    } on-error={
        :log error "ERRORE upload $ipScanFile"
    }
} else={
    :log warning "Nessun host trovato"
}

:if ($uploadOK) do={
    :log info "=== IP-SCAN COMPLETATO: $hostsFound hosts unici ==="
} else={
    :if ($hostsFound = 0) do={
        :log warning "=== IP-SCAN: nessun host ==="
    } else={
        :log error "=== IP-SCAN: errore upload ==="
    }
}

# Cleanup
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
