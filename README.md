# MKreporter - MikroTik Backup & Report System

Sistema di backup automatico e reportistica per dispositivi MikroTik RouterOS.

## Funzionalità

### mikrotik_backup_report.rsc
Script principale che esegue:
- **Backup binario** (.backup) - restore completo del dispositivo
- **Export testuale** (.rsc) - configurazione leggibile e importabile
- **Report dettagliato** (.txt) con:
  - System resource e routerboard info
  - Interfacce di rete
  - Indirizzi IP e tabella di routing
  - Neighbors / LLDP
  - Bridge e Bridge Ports (Spanning Tree)
  - VLAN (Bridge VLAN e Interface VLAN)
  - Configurazione DNS
  - Utenti configurati
- **DHCP Leases** (file separato)
- **ARP Table** (file separato)
- **Upload automatico** via SFTP

### mikrotik_ipscan.rsc
Script separato per network discovery:
- Scansiona automaticamente tutte le network configurate sul dispositivo
- Raccoglie: IP, MAC Address, DNS Name, SNMP, NetBIOS
- Genera report dettagliato
- Upload automatico via SFTP
- Schedulabile indipendentemente dal backup

## Naming Convention

I file generati seguono questo formato:
```
[CodiceCliente]_[NomeCliente]_[DeviceName]_[GiornoSettimana]
```

Esempio: `70791_Domarc_DA-RT-CORE_lun.backup`

Il sistema mantiene automaticamente **7 versioni** (una per ogni giorno della settimana), sovrascrivendo settimanalmente.

## Requisiti

- MikroTik RouterOS 7.x
- Server SFTP raggiungibile dal dispositivo
- Permessi di scrittura sulla cartella SFTP di destinazione

## Installazione

### 1. Configurare il server SFTP

Assicurarsi che:
- Il server SFTP sia raggiungibile dal MikroTik
- L'utente abbia permessi di scrittura sulla cartella di destinazione
- La porta SFTP sia accessibile (default: 22)

### 2. Personalizzare gli script

Modificare i parametri all'inizio di ogni script:

```routeros
# IDENTIFICAZIONE CLIENTE
:global codCli "00000"           # Codice cliente (5 cifre)
:global nomeCli "ClientName"     # Nome cliente

# SERVER REMOTO
:global sftpServer "YOUR_SFTP_SERVER"    # IP o hostname del server SFTP
:global sftpPort "22"                     # Porta SFTP
:global sftpUser "YOUR_USERNAME"          # Username SFTP
:global sftpPassword "YOUR_PASSWORD"      # Password SFTP
:global sftpPath "/path/to/backup/folder" # Percorso cartella destinazione
```

Per lo script IP-Scan, è possibile anche configurare:
```routeros
:global ipScanDuration "30s"     # Durata scan per ogni network
```

### 3. Caricare gli script sul MikroTik

Caricare i file `.rsc` sul dispositivo tramite:
- Winbox (drag & drop)
- FTP/SFTP
- Copia/incolla nel terminale

### 4. Registrare gli script

```routeros
# Pulizia eventuali versioni precedenti
/system scheduler remove [find name="backup-giornaliero"]
/system scheduler remove [find name="ipscan-giornaliero"]
/system script remove [find name="backup-report"]
/system script remove [find name="ipscan-report"]

# Creazione script
/system script add name=backup-report source=[/file get mikrotik_backup_report.rsc contents]
/system script add name=ipscan-report source=[/file get mikrotik_ipscan.rsc contents]

# Schedulazione (esempio: backup alle 01:00, ipscan alle 12:45)
/system scheduler add name=backup-giornaliero interval=1d start-time=01:00:00 on-event="/system script run backup-report"
/system scheduler add name=ipscan-giornaliero interval=1d start-time=12:45:00 on-event="/system script run ipscan-report"
```

### 5. Test manuale

```routeros
# Test backup
/system script run backup-report

# Test IP-Scan
/system script run ipscan-report

# Verifica log
/log print where topics~"script"
```

## Aggiornamento Script

Per aggiornare uno script dopo aver caricato una nuova versione del file:

```routeros
/system script set backup-report source=[/file get mikrotik_backup_report.rsc contents]
/system script set ipscan-report source=[/file get mikrotik_ipscan.rsc contents]
```

## Troubleshooting

### Errore "maximum message size exceeded"
Il report è troppo grande. DHCP e ARP vengono già esportati come file separati per questo motivo.

### Errore DNS durante l'esecuzione
Usare l'indirizzo IP del server SFTP invece del nome DNS, oppure configurare i DNS sul MikroTik:
```routeros
/ip dns set servers=8.8.8.8,1.1.1.1
```

### Errore "no such item" durante la creazione script
Il file .rsc non è stato caricato sul dispositivo. Verificare con:
```routeros
/file print where name~"mikrotik"
```

### Upload fallito
Verificare manualmente la connessione SFTP:
```routeros
/tool fetch upload=yes url="sftp://user:pass@server:port/path/test.txt" src-path="file.txt" mode=sftp
```

### Errore neighbor print
Alcuni dispositivi potrebbero avere problemi con la risoluzione DNS dei neighbor. Lo script gestisce automaticamente questo caso con `on-error`.

## File Generati

| File | Descrizione |
|------|-------------|
| `*_.backup` | Backup binario completo |
| `*_export.rsc` | Export configurazione testuale |
| `*_report.txt` | Report dettagliato sistema |
| `*_t15_dhcp.txt` | DHCP Leases |
| `*_t16_arp.txt` | ARP Table |
| `*_ipscan.txt` | Risultati IP-Scan (solo script ipscan) |

## Struttura Report

Il report testuale include le seguenti sezioni:
- SYSTEM RESOURCE
- ROUTERBOARD INFO
- INTERFACES
- IP ADDRESSES
- ROUTING TABLE
- NEIGHBORS / LLDP
- BRIDGE
- BRIDGE PORTS (SPANNING TREE)
- BRIDGE VLAN
- VLAN INTERFACES
- DNS
- USERS

## Licenza

MIT License

## Autore

Progetto sviluppato per la gestione centralizzata di backup MikroTik.
