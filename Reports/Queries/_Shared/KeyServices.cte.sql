/*
Purpose:    Shared CTE, pasted in by "--#include KeyServices": the services a managed Windows device needs, what breaks
            without them, and whether they must start automatically.
Parameters: none
SSMS:       Run a report's query, not this file: it's a CTE, not a whole SELECT.
Times:      none
Tier:       default
Notes:      NeedsAuto = 1: Windows sets it to Automatic, so Manual is a finding too. The others start when needed, so only
            Disabled counts. Defender goes to Manual by itself when another antivirus takes over, so it's 0 here.
*/
KeyServices AS (
    SELECT ks.Name, ks.Label, ks.Area, ks.NeedsAuto, ks.Breaks FROM (VALUES
        (N'CcmExec', N'ConfigMgr client (SMS Agent Host)', N'Management', 1, N'The device stops taking policy, apps and updates.'),
        (N'Winmgmt', N'Windows Management Instrumentation', N'Management', 1, N'ConfigMgr, inventory and most management tools stop working.'),
        (N'gpsvc', N'Group Policy Client', N'Management', 1, N'Group Policy stops applying.'),
        (N'Schedule', N'Task Scheduler', N'Management', 1, N'Client health checks, updates and maintenance tasks do not run.'),
        (N'mpssvc', N'Windows Defender Firewall', N'Security', 1, N'The firewall is off, and Store apps can fail to install.'),
        (N'WinDefend', N'Microsoft Defender Antivirus', N'Security', 0, N'No antivirus, unless another product is installed.'),
        (N'EventLog', N'Windows Event Log', N'Security', 1, N'Nothing is logged: no audit trail and no troubleshooting.'),
        (N'CryptSvc', N'Cryptographic Services', N'Security', 1, N'Certificates and updates cannot be checked.'),
        (N'wuauserv', N'Windows Update', N'Updates', 0, N'No updates, from ConfigMgr, WSUS or Microsoft.'),
        (N'UsoSvc', N'Update Orchestrator', N'Updates', 0, N'Windows updates do not get scheduled.'),
        (N'BITS', N'Background Intelligent Transfer', N'Updates', 0, N'ConfigMgr and Windows Update cannot download.'),
        (N'TrustedInstaller', N'Windows Modules Installer', N'Updates', 0, N'Updates and Windows features fail to install.'),
        (N'msiserver', N'Windows Installer', N'Updates', 0, N'MSI installs fail.'),
        (N'W32Time', N'Windows Time', N'Network', 0, N'The clock drifts, and domain sign-in fails past 5 minutes.'),
        (N'Dnscache', N'DNS Client', N'Network', 0, N'Name lookups are slow or fail.'),
        (N'LanmanWorkstation', N'Workstation', N'Network', 0, N'No access to file shares.'),
        (N'Netlogon', N'Netlogon', N'Network', 0, N'Domain sign-in breaks.')
    ) AS ks (Name, Label, Area, NeedsAuto, Breaks)
)
