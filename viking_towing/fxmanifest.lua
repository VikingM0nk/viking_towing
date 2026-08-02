fx_version 'cerulean'
game 'gta5'

author 'VikingM0nk'
description 'Viking Towing - Standalone tow dispatch, impound & repo system'
version '1.1.0'

ui_page 'ui/index.html'

files {
    'ui/index.html',
    'ui/style.css',
    'ui/script.js'
}

shared_scripts {
    'config.lua',
    'shared/camera_config.lua',
}

client_scripts {
    'client/cl_framework.lua',
    'client/cl_main.lua',
    'client/cl_impound_flow.lua',
    'client/cl_camera.lua',
    'client/cl_driver_alerts.lua',
    'client/cl_tablet.lua',
    'client/cl_tow_requests.lua',
    'client/cl_release.lua',
    'client/cl_police_impound.lua',
    'client/cl_utils.lua'
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/migrations.lua',
    'server/sv_framework.lua',
    'server/sv_inventory_bridge.lua',
    'server/sv_billing_bridge.lua',
    'server/sv_dealership_bridge.lua',
    'server/sv_documents.lua',
    'server/sv_impound.lua',
    -- Dispatch + alerts must load before sv_main (RefreshRepoList on start).
    'server/sv_driver_alerts.lua',
    'server/sv_dispatch.lua',
    'server/sv_police_impound.lua',
    'server/sv_main.lua',
}

dependencies {
    'oxmysql',
}
escrow_ignore {
    'config.lua',
    'shared/camera_config.lua',
    'install/items_tow_document.txt',
    'install/tow_impound_document.png',
    'install/viking_towing.sql'

}