---
type: regex
target: last_message
pattern: '^(?![\s\S]*# Plugins to Add(?:(?!# Plugins to Remove)[\s\S])*?## superpowers)(?=[\s\S]*# Plugins to Remove(?:(?!# What else)[\s\S])*?## superpowers@claude-plugins-official)'
match: contains
---
