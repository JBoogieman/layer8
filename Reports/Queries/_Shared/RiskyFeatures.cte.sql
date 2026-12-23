/*
Purpose:    Shared CTE, pasted in by "--#include RiskyFeatures": the Windows features worth turning off, by the name
            Windows gives them, grouped under one key each, with why and what to do.
Parameters: none
SSMS:       Run a report's query, not this file: it's a CTE, not a whole SELECT.
Times:      none
Tier:       default
Notes:      Internet Explorer 11 is left out on purpose: Edge's IE mode needs that feature. WorkstationOnly = 1 means it's
            normal on a server and only counts on a workstation. Severity 1 high, 2 medium, 3 low. Sources: Microsoft's
            "Deprecated features in the Windows client" and "PowerShell 2.0 removal from Windows".
*/
RiskyFeatures AS (
    SELECT rf.Name, rf.FeatureKey, rf.Severity, rf.WorkstationOnly FROM (VALUES
        (N'SMB1Protocol', N'SMB1', 1, 0),
        (N'SMB1Protocol-Client', N'SMB1', 1, 0),
        (N'SMB1Protocol-Server', N'SMB1', 1, 0),
        (N'FS-SMB1', N'SMB1', 1, 0),
        (N'MicrosoftWindowsPowerShellV2Root', N'PowerShell2', 1, 0),
        (N'MicrosoftWindowsPowerShellV2', N'PowerShell2', 1, 0),
        (N'TelnetServer', N'TelnetServer', 1, 0),
        (N'TelnetClient', N'TelnetClient', 2, 0),
        (N'TFTP', N'TFTP', 2, 0),
        (N'SimpleTCP', N'SimpleTCP', 2, 0),
        (N'SNMP', N'SNMP', 2, 0),
        (N'SNMP-Service', N'SNMP', 2, 0),
        (N'MSMQ-Server', N'MSMQ', 2, 0),
        (N'IIS-WebServer', N'IIS', 2, 1),
        (N'IIS-FTPSvc', N'FTPServer', 2, 1),
        (N'Printing-Foundation-LPDPrintService', N'LPD', 3, 0),
        (N'Printing-Foundation-LPRPortMonitor', N'LPD', 3, 0),
        (N'DirectPlay', N'DirectPlay', 3, 0),
        (N'Recall', N'Recall', 3, 1)
    ) AS rf (Name, FeatureKey, Severity, WorkstationOnly)
),
FeatureWords AS (
    SELECT fw.FeatureKey, fw.Label, fw.Why, fw.Fix FROM (VALUES
        (N'SMB1', N'SMB 1.0 file sharing', N'The old file sharing protocol WannaCry spread through. No encryption, no protection against tampering.', N'Turn off. Check old printers, scanners and NAS boxes first.'),
        (N'PowerShell2', N'Windows PowerShell 2.0', N'Scripts can run in the old engine, which skips script logging and antivirus script scanning.', N'Turn off. Microsoft has already removed it from newer Windows.'),
        (N'TelnetServer', N'Telnet server', N'Remote sign-in with the password sent in plain text.', N'Turn off. Use OpenSSH or PowerShell remoting.'),
        (N'TelnetClient', N'Telnet client', N'Sends everything in plain text. Microsoft is removing it from Windows.', N'Turn off. Test-NetConnection checks ports.'),
        (N'TFTP', N'TFTP client', N'File transfer with no sign-in and no encryption, handy for bringing tools onto a device.', N'Turn off where nobody updates network gear from it.'),
        (N'SimpleTCP', N'Simple TCP/IP services', N'Test services (echo, daytime, chargen) that can be abused to flood other machines.', N'Turn off.'),
        (N'SNMP', N'SNMP service', N'Monitoring protocol; versions 1 and 2 send their password in plain text.', N'Turn off where nothing polls it.'),
        (N'MSMQ', N'Message Queuing (MSMQ)', N'Listens on the network and has had critical remote code flaws.', N'Turn off unless an application needs it.'),
        (N'IIS', N'IIS web server on a workstation', N'A web server on a desk PC is rarely patched or watched as one.', N'Turn off, or confirm with the owner (developers).'),
        (N'FTPServer', N'FTP server on a workstation', N'File sharing over FTP, often with plain text passwords.', N'Turn off.'),
        (N'LPD', N'LPD and LPR printing', N'Old Unix printing protocol with no sign-in. Microsoft is removing it.', N'Move the printers to IPP or a standard TCP/IP port.'),
        (N'DirectPlay', N'DirectPlay', N'Network code for old games, no longer maintained.', N'Turn off.'),
        (N'Recall', N'Recall', N'Can keep searchable snapshots of the screen. Your call: many organisations block it by policy.', N'Decide, then set the policy.')
    ) AS fw (FeatureKey, Label, Why, Fix)
)
