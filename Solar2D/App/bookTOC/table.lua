local sceneName = ...
--
local scene = require('controller.scene').new(sceneName, {
    components = {
      layers = { { bg={} } },
      audios = { },
      groups = { },
      timers = { },
      variables = { },
      page = { "statusTable" }
    },
    commands = { },
    onInit = function(scene) print("onInit") end
})
--
return scene
