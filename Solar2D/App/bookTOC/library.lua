local sceneName = ...
--
local scene = require('controller.scene').new(sceneName, {
    name = "library",
    components = {
    layers = {
          {  bg={
                            } },
          {  filterBar={
                            } },
          {  filterOn={
                            } },
          {  filterAll={
                            } },
          {  filterDownloaded={
                            } },
          {  filterNotPurchased={
                            } },
          {  rect12={
                            } },
          {  rect11={
                            } },
          {  rect10={
                            } },
          {  rect9={
                            } },
          {  rect8={
                            } },
          {  rect7={
                            } },
          {  rect6={
                            } },
          {  rect5={
                            } },
          {  rect4={
                            } },
          {  rect3={
                            } },
          {  bookOneIcon={
                            } },
          {  bookFreeIcon={
                            } },
          {  bookOneLabel={
                            } },
          {  restoreBtn={
                            } },
          {  purchaseBtn={
                            } },
          {  savingTxt={
                            } },
          {  savedBtn={
                            } },
          {  downloadBtn={
                            } },
    
      { statusTxt = { class= { "dynamictext" } } },},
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
