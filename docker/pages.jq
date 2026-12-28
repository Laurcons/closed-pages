# Turns the parsed config into one {host, status, html} object per domain,
# plus {warn} objects for entries that had to be skipped or corrected.
# "_default" is the page for domains without an entry of their own.

def builtin: {
  title: "{domain}", headline: "This site is closed",
  message: "It is no longer being maintained.",
  signed: "", lang: "en", theme: "dark", status: 200
};

def valid_host: test("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z0-9-]+$");

# Keeps the known fields that have a usable value.
def clean:
  with_entries(select((.key | in(builtin)) and (.value | type == "string" or type == "number")))
  | if has("status") then .status |= (tonumber? // 0) else . end
  | if has("status") and ([.status] | inside([200, 410, 503]) | not) then del(.status) else . end;

def problems($name):
  (keys_unsorted - (builtin | keys) - ["aliases"] | .[] | {warn: "\($name): unknown setting \"\(.)\" ignored"}),
  (select(has("status") and (clean | has("status") | not)) | {warn: "\($name): status must be 200, 410 or 503, using the default"});

def html:
  (if .theme == "light" then {bg: "#ffffff", fg: "#333333", h: "#111111"}
   else {bg: "#2a2e35", fg: "#b2becd", h: "#e6ebf2"} end) as $c
  | "<!doctype html>
<html lang=\"\(.lang | @html)\">
<head>
<meta charset=\"utf-8\">
<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">
<title>\(.title | @html)</title>
<style>
body { margin: 0; padding: clamp(40px, 14vh, 140px) 24px 40px; background: \($c.bg); color: \($c.fg); font: 20px/1.5 Helvetica, Arial, sans-serif; }
main { max-width: 650px; margin: 0 auto; overflow-wrap: break-word; }
h1 { margin: 0 0 24px; color: \($c.h); font-size: clamp(34px, 8vw, 50px); line-height: 1.15; }
p { margin: 0 0 20px; }
</style>
</head>
<body>
<main>
<h1>\(.headline | @html)</h1>
\(.message | tostring | split("\n") | map(select(test("\\S")) | "<p>\(@html)</p>") | join("\n"))
\(if (.signed | tostring) != "" then "<p>&mdash; \(.signed | @html)</p>" else "" end)
</main>
</body>
</html>";

def page($host; $settings):
  {host: $host, status: $settings.status,
   html: (if $host == "_default" then $settings
          else $settings | map_values(if type == "string" then gsub("\\{domain\\}"; $host) else . end) end | html)};

(if type == "object" then . else {} end) as $config
| ($config.default | if type == "object" then . else {} end) as $default
| (builtin + ($default | clean)) as $base
| ($default | problems("default")),
  page("_default"; $base),
  ($config | del(.default) | to_entries[]
   | (.key | ascii_downcase) as $name | .value as $site
   | if ($site | type) != "object" then {warn: "\($name): not a list of settings, using the default page"}
     else
       ($site | problems($name)),
       ([$name] + ($site.aliases | if type == "array" then map(tostring | ascii_downcase) elif type == "string" then [ascii_downcase] else [] end)
        | unique[]
        | if valid_host then page(.; $base + ($site | clean)) else {warn: "\"\(.)\" is not a valid domain, skipped"} end)
     end)
