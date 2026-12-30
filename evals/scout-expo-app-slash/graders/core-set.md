---
type: regex
target: last_message
pattern: '^(?![\s\S]*# Plugins to Add(?:(?!# Plugins to Remove)[\s\S])*?## superpowers)(?=[\s\S]*# Plugins to Add(?:(?!# Plugins to Remove)[\s\S])*?## expo@)(?=[\s\S]*# Plugins to Add(?:(?!# Plugins to Remove)[\s\S])*?## supabase@)(?=[\s\S]*# Plugins to Add(?:(?!# Plugins to Remove)[\s\S])*?## sentry@)'
match: contains
---
