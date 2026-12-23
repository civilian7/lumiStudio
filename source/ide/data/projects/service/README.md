# $(Title)

$(Description)

- `$(Name).Service.pas`: the routes and what they do
- `config/server.json`: the server's configuration for development (SQLite, port 8080)
- `tests/`: the tests, without a network

```
lumi run              serve it: http://127.0.0.1:8080/$(LowerName)
lumi tests tests      run the tests
lumi check            compare the routes with openapi.json
lumi client           write openapi.json and the unit that calls the service
```

`lumi run` lets a request without a token do everything, on this machine only. A server others reach needs `auth` in its configuration.
