@echo off
setlocal
set "SELF=%~f0"
set "TMPPS=%TEMP%\cmd_rpg_%RANDOM%_%RANDOM%.ps1"
powershell.exe -NoProfile -Command "$s=[IO.File]::ReadAllText($env:SELF);$m=':__PS_PAYLOAD__';$i=$s.LastIndexOf($m);if($i -lt 0){exit 1};[IO.File]::WriteAllText($env:TMPPS,$s.Substring($i+$m.Length).TrimStart([char]13,[char]10),[Text.UTF8Encoding]::new($false))"
if errorlevel 1 exit /b 1
powershell.exe -NoProfile -File "%TMPPS%"
del /q "%TMPPS%" >nul 2>&1
pause
exit /b
:__PS_PAYLOAD__
$ErrorActionPreference='Stop'
$base='https://bfnxfvuvdzqcsabhojgs.supabase.co'
$key='';$session=$null;$game=$null
function GetKey {if(!$script:key){$script:key=(Read-Host 'Supabase PUBLIC publishable/anon key').Trim()};if($script:key -notmatch '^(sb_publishable_|eyJ)'){throw 'Only public key accepted'}}
function Request($path,$method='GET',$body=$null,$authenticated=$false){GetKey;$h=@{apikey=$script:key};if($authenticated){if(!$script:session){throw 'Login required'};$h.Authorization='Bearer '+$script:session.access_token}else{$h.Authorization='Bearer '+$script:key};$a=@{Uri=($base+$path);Method=$method;Headers=$h;TimeoutSec=30};if($null -ne $body){$a.Body=$body|ConvertTo-Json -Depth 8 -Compress;$a.ContentType='application/json'};Invoke-RestMethod @a}
function EmailAuth($signup){$email=Read-Host 'Email';$pw=Read-Host 'Password (visible on screen)';$path=if($signup){'/auth/v1/signup'}else{'/auth/v1/token?grant_type=password'};$r=Request $path 'POST' @{email=$email;password=$pw};if($r.access_token){$script:session=$r;Write-Host 'Signed in.'}else{Write-Host 'Check confirmation email.'}}
function SocialAuth($provider) {
 GetKey;$port=18765;$redirect="http://127.0.0.1:$port/callback/";$listener=[Net.HttpListener]::new();$listener.Prefixes.Add("http://127.0.0.1:$port/");try{$listener.Start()}catch{throw 'Local callback listener failed. Close other game windows.'}
 try{$url=$base+'/auth/v1/authorize?provider='+[uri]::EscapeDataString($provider)+'&redirect_to='+[uri]::EscapeDataString($redirect);Write-Host ('Allow this Redirect URL in Supabase: '+$redirect);Start-Process $url;$deadline=[DateTime]::UtcNow.AddMinutes(8);$token=$null
 while([DateTime]::UtcNow -lt $deadline -and !$token){$pending=$listener.GetContextAsync();while(!$pending.IsCompleted -and [DateTime]::UtcNow -lt $deadline){Start-Sleep -Milliseconds 150};if(!$pending.IsCompleted){break};$ctx=$pending.GetAwaiter().GetResult();$path=$ctx.Request.Url.AbsolutePath
 if($path -eq '/callback/'){$html=@'
<!doctype html><meta charset="utf-8"><title>CMD RPG Login</title><p id="status">Completing sign in...</p><script>
const p=new URLSearchParams(location.hash.slice(1));const t=p.get('access_token');if(!t){document.getElementById('status').textContent='No token received. Check redirect URL.';}else{fetch('/token/',{method:'POST',headers:{'Content-Type':'text/plain'},body:t}).then(r=>document.getElementById('status').textContent=r.ok?'Login received. Return to CMD RPG.':'Login callback failed.').catch(()=>document.getElementById('status').textContent='Cannot reach game.');history.replaceState(null,'',location.pathname);}
</script>
'@;$bytes=[Text.Encoding]::UTF8.GetBytes($html);$ctx.Response.ContentType='text/html; charset=utf-8';$ctx.Response.OutputStream.Write($bytes,0,$bytes.Length)}elseif($path -eq '/token/' -and $ctx.Request.HttpMethod -eq 'POST'){$reader=[IO.StreamReader]::new($ctx.Request.InputStream);$candidate=$reader.ReadToEnd();$reader.Dispose();if($candidate -match '^[A-Za-z0-9_.-]{50,8192}$'){$token=$candidate}else{$ctx.Response.StatusCode=400}}else{$ctx.Response.StatusCode=404};$ctx.Response.Close()}
 if(!$token){throw 'Social login timed out.'};$user=Invoke-RestMethod -Uri ($base+'/auth/v1/user') -Headers @{apikey=$script:key;Authorization=('Bearer '+$token)} -TimeoutSec 30;$script:session=@{access_token=$token;user=$user};Write-Host ($provider+' signed in: '+$user.email)
 }finally{$listener.Stop();$listener.Close()}
}
function NewGame {$script:game=@{level=1;exp=0;gold=100;hp=100;maxhp=100;atk=10;weapon=0;potion=2}}
function SaveGame {if(!$game){throw 'Start game first'};if(!$session){throw 'Sign in first'};$user=Request '/auth/v1/user' 'GET' $null $true;$h=@{apikey=$script:key;Authorization=('Bearer '+$script:session.access_token);Prefer='resolution=merge-duplicates,return=minimal'};$payload=@{user_id=$user.id;data=$game}|ConvertTo-Json -Depth 6;Invoke-RestMethod -Uri ($base+'/rest/v1/rpg_saves?on_conflict=user_id') -Method Post -Headers $h -ContentType 'application/json' -Body $payload -TimeoutSec 30|Out-Null;Write-Host 'Online save complete.'}
function LoadGame {$user=Request '/auth/v1/user' 'GET' $null $true;$rows=Request ('/rest/v1/rpg_saves?user_id=eq.'+$user.id+'&select=data') 'GET' $null $true;if(!$rows){Write-Host 'No online save';return};$g=$rows[0].data;$new=@{};foreach($name in @('level','exp','gold','hp','maxhp','atk','weapon','potion')){$v=0;if(![int]::TryParse([string]$g.$name,[ref]$v) -or $v -lt 0 -or $v -gt 100000000){throw 'Invalid save data'};$new[$name]=$v};if($new.level -lt 1 -or $new.maxhp -lt 1 -or $new.hp -gt $new.maxhp -or $new.weapon -gt 100){throw 'Invalid save data'};$script:game=$new;Write-Host 'Loaded.'}
function Chance($target){if($target -le 10){return 90};if($target -le 20){return 70};if($target -le 30){return 50};if($target -le 40){return 45};if($target -le 50){return 35};if($target -le 70){return 25};return 15}
function ChanceTable {Write-Host '===== UPGRADE CHANCE TABLE =====';Write-Host '+1 to +10: 90%';Write-Host '+11 to +20: 70%';Write-Host '+21 to +30: 50%';Write-Host '+31 to +40: 45%';Write-Host '+41 to +50: 35%';Write-Host '+51 to +70: 25%';Write-Host '+71 to +100: 15%';Write-Host 'MAX +100. Failure consumes gold, level stays unchanged.'}
function Upgrade {$g=$script:game;ChanceTable;if($g.weapon -ge 100){Write-Host 'MAX +100 reached!';return};$target=$g.weapon+1;$cost=$target*50;$chance=Chance $target;Write-Host "Current +$($g.weapon) / Target +$target / Cost $cost Gold / Success $chance%";if((Read-Host '1 Upgrade / 2 Cancel') -ne '1'){return};if($g.gold -lt $cost){Write-Host 'Not enough gold!';return};$g.gold-=$cost;$roll=Get-Random -Minimum 1 -Maximum 101;if($roll -le $chance){$g.weapon++;$g.atk+=5;Write-Host "SUCCESS! Weapon +$($g.weapon) ATK $($g.atk)"}else{Write-Host "FAILED! Weapon stays +$($g.weapon)."}}
function Play {while($script:game){$g=$script:game;Write-Host "`nLEVEL $($g.level) HP $($g.hp)/$($g.maxhp) ATK $($g.atk) WEAPON +$($g.weapon) EXP $($g.exp) GOLD $($g.gold) POTION $($g.potion)";Write-Host '1 Hunt  2 Shop  3 Upgrade  4 Potion  5 Save online  6 Return  7 Chance table';$c=Read-Host 'Select';switch($c){
'1'{$mhp=Get-Random -Minimum 40 -Maximum 70;$matk=Get-Random -Minimum 5 -Maximum 10;while($mhp -gt 0 -and $g.hp -gt 0){Write-Host "Monster HP $mhp / Your HP $($g.hp)";$action=Read-Host '1 Attack / 2 Run';if($action -eq '2'){break};if($action -ne '1'){Write-Host 'Invalid selection';continue};$mhp-=$g.atk;if($mhp -le 0){$g.exp+=20;$g.gold+=20;Write-Host 'Win! +20 EXP +20 Gold';break};$g.hp-=$matk};if($g.hp -le 0){Write-Host 'GAME OVER';$script:game=$null;break};while($g.exp -ge 50){$g.exp-=50;$g.level++;$g.maxhp+=20;$g.atk+=5;$g.hp=$g.maxhp;Write-Host 'LEVEL UP!'}}
'2'{if($g.gold -ge 20){$g.gold-=20;$g.potion++;Write-Host 'Potion bought'}else{Write-Host 'Not enough gold'}}
'3'{Upgrade}
'4'{if($g.potion -gt 0 -and $g.hp -lt $g.maxhp){$g.potion--;$g.hp=[Math]::Min($g.maxhp,$g.hp+50)}else{Write-Host 'Cannot use potion'}}
'5'{SaveGame}
'6'{return}
'7'{ChanceTable}
}}}
while($true){try{Write-Host "`n===== CMD RPG ONLINE =====";Write-Host ('Account: '+$(if($session){'Signed in'}else{'Signed out'}));Write-Host '1 Email sign up  2 Email login  3 Google login  4 Kakao login';Write-Host '5 New game  6 Load online  7 Continue game';Write-Host '8 Save online  9 Logout  0 Exit';$c=Read-Host 'Select';switch($c){'1'{EmailAuth $true};'2'{EmailAuth $false};'3'{SocialAuth 'google'};'4'{SocialAuth 'kakao'};'5'{NewGame;Play};'6'{LoadGame};'7'{if($game){Play}else{Write-Host 'Start or load a game'}};'8'{SaveGame};'9'{$session=$null;Write-Host 'Logged out'};'0'{exit}}}catch{Write-Host ('Error: '+$_.Exception.Message)}}
