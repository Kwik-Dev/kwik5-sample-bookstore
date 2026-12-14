local exports = {}

-- for varOne
exports.messageInit = function(UI)
  return "please select a fruit"
end

exports.messageCorrect = function(UI)
  return "You choose " + UI.varOne + " . Success."
end

exports.messageWrong = function(UI)
  return "You choose " + UI.varOne " but it is not a fruit. Please try again"
end

exports.messagedFailed = function(UI)
  return "You missed 5 times. Failed the validation"
end

return exports