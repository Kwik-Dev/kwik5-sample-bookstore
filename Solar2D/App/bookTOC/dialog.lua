local sceneName = ...
--
local scene = require('controller.scene').new(sceneName, {
    name = "dialog",
    components = {
      layers = {
          {  bg={
                            } },
          {  hideOverlayBtn={
                            } },
          {  purchaseBtn={
                            } },
          {  savingTxt={
                            } },
          {  savedBtn={
                            } },
          {  downloadBtn={
                            } },
          {  bookOneIcon={
                            } },
          {  bookFreeIcon={
                            } },
          {  infoTxt={
                            } },
    },
      audios = {  },
      groups = {  },
      timers = {  },
      variables = {  },
      page = { "bookstore" }
     },
    commands = {  },
    onInit = function(scene) print("onInit") end
})
--
return scene
