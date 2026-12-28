# Read module metadata over stdio

After activating `gx_mcp`, configure the MCP client with an absolute path to a generated project. Use an absolute executable path if the client does not inherit PATH.

```json
{
  "mcpServers": {
    "gx": {"command": "gx-mcp", "args": ["/absolute/path/to/shop_demo"]}
  }
}
```

Restart the client, list tools, then call `gx_modules` with `{}`. After `gx generate`, call `gx_routes` to compare application targets. No write or build tool is exposed by this configuration.
