@echo off
title HypixelRecreation phone server - start
C:\Windows\System32\OpenSSH\ssh.exe -i "%USERPROFILE%\.ssh\phone_ed25519" -p 8022 -o BatchMode=yes -o ConnectTimeout=10 -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="%USERPROFILE%\.ssh\known_hosts_phone" u0_a406@100.101.143.113 "bash ~/HypixelRecreation/termux/start.sh"
if errorlevel 1 echo Phone unreachable? Make sure Tailscale is on and Termux sshd is running on the phone.
echo.
pause