# ============================================================================
# MikroTik Backup & Report Script v3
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

# ============================================================================
:global deviceName [/system identity get name]
:global dateRaw [/system clock get date]
:global timeRaw [/system clock get time]

# Calcola giorno della settimana (1=lun ... 7=dom)
# Metodo: calcola giorni totali da una data di riferimento nota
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

:log info "Data: $dateRaw -> anno=$year mese=$month giorno=$day -> $dayOfWeek"

# Nome file: CodCli_NomeCli_DeviceName_GiornoSettimana
:global baseName ($codCli . "_" . $nomeCli . "_" . $deviceName . "_" . $dayOfWeek)

:log info "=== Avvio Backup - $baseName ==="

# ============================================================================
# 1) PULIZIA VECCHI FILE E BACKUP
# ============================================================================
:log info "Rimozione vecchi file con stesso nome..."
:do {/file remove [find name="$baseName.backup"]} on-error={}
:do {/file remove [find name="$baseName_export.rsc"]} on-error={}
:do {/file remove [find name="$baseName_report.txt"]} on-error={}
:delay 1s

:log info "Creazione backup..."
/system backup save name=$baseName dont-encrypt=yes
:delay 2s

:log info "Creazione export..."
/export file="$baseName_export"
:delay 2s

# ============================================================================
# 2) REPORT - Export multipli in file separati poi uniti
# ============================================================================
:log info "Creazione report..."

:global reportName "$baseName_report"

# Genera exports delle varie sezioni
/system resource print file="$baseName_t1_system"
:delay 1s
/system routerboard print file="$baseName_t2_routerboard"
:delay 1s
/interface print detail file="$baseName_t3_interfaces"
:delay 1s
/ip address print detail file="$baseName_t4_ipaddr"
:delay 1s
/ip route print detail file="$baseName_t5_routes"
:delay 1s
:do {
    /ip neighbor print detail file="$baseName_t6_neighbors"
} on-error={:log warning "Neighbor print fallito - skip"}
:delay 1s
/interface bridge print detail file="$baseName_t7_bridge"
:delay 1s
/interface bridge port print detail file="$baseName_t8_brports"
:delay 1s
/interface bridge vlan print detail file="$baseName_t9_brvlan"
:delay 1s
/interface vlan print detail file="$baseName_t10_vlan"
:delay 1s
/ip dns print file="$baseName_t11_dns"
:delay 1s
/ip firewall filter print file="$baseName_t12_fwfilter"
:delay 1s
/ip firewall nat print file="$baseName_t13_fwnat"
:delay 1s
/user print file="$baseName_t14_users"
:delay 1s

:local dhcpFileName ($baseName . "_t15_dhcp")
:local arpFileName ($baseName . "_t16_arp")

:log info "Creazione file DHCP leases: $dhcpFileName"
:do {
    /ip dhcp-server lease print file=$dhcpFileName
    :delay 2s
    :log info "File DHCP creato"
} on-error={
    :log warning "DHCP server non presente o errore - skip"
}

:log info "Creazione file ARP table: $arpFileName"
/ip arp print file=$arpFileName
:delay 2s
:log info "File ARP creato"
:delay 2s

# Costruisci header del report
:global rpt "================================================================================
MIKROTIK DEVICE REPORT
================================================================================
Codice Cliente: $codCli
Nome Cliente:   $nomeCli
Device:         $deviceName
Data:           $dateRaw $timeRaw
================================================================================

"

# Leggi e aggiungi ogni sezione
:log info "Assemblaggio report..."

# System
:set rpt ($rpt . "
================================================================================
SYSTEM RESOURCE
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t1_system.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# Routerboard
:set rpt ($rpt . "

================================================================================
ROUTERBOARD INFO
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t2_routerboard.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# Interfaces
:set rpt ($rpt . "

================================================================================
INTERFACES
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t3_interfaces.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# IP Addresses
:set rpt ($rpt . "

================================================================================
IP ADDRESSES
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t4_ipaddr.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# Routes
:set rpt ($rpt . "

================================================================================
ROUTING TABLE
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t5_routes.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# Neighbors (LLDP)
:set rpt ($rpt . "

================================================================================
NEIGHBORS / LLDP
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t6_neighbors.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# Bridge
:set rpt ($rpt . "

================================================================================
BRIDGE
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t7_bridge.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# Bridge Ports
:set rpt ($rpt . "

================================================================================
BRIDGE PORTS (SPANNING TREE)
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t8_brports.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# Bridge VLAN
:set rpt ($rpt . "

================================================================================
BRIDGE VLAN
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t9_brvlan.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# VLAN Interfaces
:set rpt ($rpt . "

================================================================================
VLAN INTERFACES
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t10_vlan.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# DNS
:set rpt ($rpt . "

================================================================================
DNS
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t11_dns.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# Users
:set rpt ($rpt . "

================================================================================
USERS
================================================================================
")
:do {
    :local f [/file get [find name="$baseName_t14_users.txt"] contents]
    :set rpt ($rpt . $f)
} on-error={:set rpt ($rpt . "N/A")}

# DHCP Leases e ARP Table
# NOTA: DHCP e ARP sono uploadati come file separati per evitare limite dimensione
:set rpt ($rpt . "

================================================================================
DHCP LEASES
================================================================================
Vedi file separato: " . $baseName . "_t15_dhcp.txt

================================================================================
ARP TABLE
================================================================================
Vedi file separato: " . $baseName . "_t16_arp.txt")

# Footer
:set rpt ($rpt . "

================================================================================
END OF REPORT
================================================================================
")

# Scrivi report finale
:log info "Scrittura report finale..."
/file print file=$reportName where name="zzzzz_nothing_zzzzz"
:delay 1s
/file set [find name="$reportName.txt"] contents=$rpt

:log info "Report creato: $reportName.txt"

# Pulizia file temporanei (esclusi t15_dhcp e t16_arp che verranno uploadati)
:log info "Pulizia file temporanei (esclusi DHCP e ARP)..."
:foreach f in=[/file find where name~"$baseName_t"] do={
    :local fname [/file get $f name]
    :if (($fname~"t15_dhcp") or ($fname~"t16_arp")) do={
        :log info "  - $fname (mantenuto per upload)"
    } else={
        /file remove $f
    }
}
:log info "File temporanei rimossi"

# ============================================================================
# 3) VERIFICA CONNESSIONE E UPLOAD SFTP/SCP
# ============================================================================
:delay 2s
:log info "Verifica connessione al server $sftpServer..."

:global backupFile "$baseName.backup"
:global exportFile "$baseName_export.rsc"
:global reportFile "$reportName.txt"
:global uploadOK false
:global uploadErrors ""

# Skip test - procedi direttamente all'upload

# Upload files usando sintassi URL
:log info "Inizio upload files..."

# Costruisci URL completi (con porta personalizzata)
:local urlBackup ("sftp://" . $sftpUser . ":" . $sftpPassword . "@" . $sftpServer . ":" . $sftpPort . "/" . $sftpPath . "/" . $backupFile)
:local urlExport ("sftp://" . $sftpUser . ":" . $sftpPassword . "@" . $sftpServer . ":" . $sftpPort . "/" . $sftpPath . "/" . $exportFile)
:local urlReport ("sftp://" . $sftpUser . ":" . $sftpPassword . "@" . $sftpServer . ":" . $sftpPort . "/" . $sftpPath . "/" . $reportFile)

# Upload backup
:log info "Upload $backupFile..."
:do {
    /tool fetch upload=yes url=$urlBackup src-path=$backupFile mode=sftp
    :log info "OK: $backupFile caricato"
} on-error={
    :log error "ERRORE upload $backupFile"
    :set uploadErrors ($uploadErrors . "Backup fallito. ")
}
:delay 2s

# Upload export
:log info "Upload $exportFile..."
:do {
    /tool fetch upload=yes url=$urlExport src-path=$exportFile mode=sftp
    :log info "OK: $exportFile caricato"
} on-error={
    :log error "ERRORE upload $exportFile"
    :set uploadErrors ($uploadErrors . "Export fallito. ")
}
:delay 2s

# Upload report
:log info "Upload $reportFile..."
:do {
    /tool fetch upload=yes url=$urlReport src-path=$reportFile mode=sftp
    :log info "OK: $reportFile caricato"
} on-error={
    :log error "ERRORE upload $reportFile"
    :set uploadErrors ($uploadErrors . "Report fallito. ")
}
:delay 2s

# Upload DHCP leases (file separato)
:local dhcpFile ($baseName . "_t15_dhcp.txt")
:do {
    :if ([:len [/file find name=$dhcpFile]] > 0) do={
        :log info "Upload $dhcpFile..."
        :local urlDhcp ("sftp://" . $sftpUser . ":" . $sftpPassword . "@" . $sftpServer . ":" . $sftpPort . "/" . $sftpPath . "/" . $dhcpFile)
        /tool fetch upload=yes url=$urlDhcp src-path=$dhcpFile mode=sftp
        :log info "OK: $dhcpFile caricato"
    }
} on-error={:log warning "DHCP file non caricato"}
:delay 1s

# Upload ARP table (file separato)
:local arpFile ($baseName . "_t16_arp.txt")
:do {
    :if ([:len [/file find name=$arpFile]] > 0) do={
        :log info "Upload $arpFile..."
        :local urlArp ("sftp://" . $sftpUser . ":" . $sftpPassword . "@" . $sftpServer . ":" . $sftpPort . "/" . $sftpPath . "/" . $arpFile)
        /tool fetch upload=yes url=$urlArp src-path=$arpFile mode=sftp
        :log info "OK: $arpFile caricato"
    }
} on-error={:log warning "ARP file non caricato"}
:delay 1s

# Riepilogo upload
:if ([:len $uploadErrors] = 0) do={
    :set uploadOK true
    :log info "=== UPLOAD COMPLETATO CON SUCCESSO ==="
} else={
    :log error "=== UPLOAD CON ERRORI: $uploadErrors ==="
}

:log info "=== BACKUP COMPLETATO ==="
:log info "Files: $backupFile, $exportFile, $reportFile"
:if ($uploadOK) do={
    :log info "Stato Upload: SUCCESSO"
} else={
    :log warning "Stato Upload: FALLITO - $uploadErrors"
}

# Pulizia file DHCP e ARP dopo upload
:log info "Pulizia file DHCP e ARP..."
:do {/file remove [find name~"$baseName_t15_dhcp"]} on-error={}
:do {/file remove [find name~"$baseName_t16_arp"]} on-error={}

# Cleanup variabili globali
:set codCli
:set nomeCli
:set sftpServer
:set sftpUser
:set sftpPassword
:set sftpPath
:set sftpPort
:set deviceName
:set dateRaw
:set timeRaw
:set dayOfWeek
:set baseName
:set reportName
:set rpt
:set backupFile
:set exportFile
:set reportFile
:set uploadOK
:set uploadErrors
