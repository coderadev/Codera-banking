fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'Codera-banking'
description 'Codera banking'
author 'Codera'
version '1.0.0'

provide 'banking'

dependencies { 'oxmysql', 'ox_lib' }

shared_scripts { '@ox_lib/init.lua', 'codera-bridge.lua', 'codera-config.lua' }
client_script 'codera-client/codera-client.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', 'codera-server/codera-server.lua' }

ui_page 'codera-web/codera-index.html'
files { 'codera-web/*' }
