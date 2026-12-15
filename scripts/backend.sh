# Local configuration, sourced by the optional renderer maintenance tools.
base="$HOME/Library/Application Support/Mova"
config="$base/backend.json"
app=$(plutil -extract app raw "$config")
extName=$(plutil -extract executable raw "$config")
identifier=$(plutil -extract identifier raw "$config")
backend="$base/backend"
[[ ( "$app" == "$HOME/Applications/"*.app || "$app" == /Applications/*.app ) && "$extName" == [a-zA-Z]* && "$extName" != */* ]]
