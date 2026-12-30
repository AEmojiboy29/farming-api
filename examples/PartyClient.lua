-- Game server module. Enable HttpService, then call PartyClient.Sync
-- with the accounts currently in the server and the target read from
-- the reporter account. The response says which account gets the kill.

local HttpService = game:GetService("HttpService")

local PartyClient = {
	BaseUrl = "http://127.0.0.1:8787",
	Key = "dev-key",
}

local function request(method, path, payload)
	local response = HttpService:RequestAsync({
		Url = PartyClient.BaseUrl .. path,
		Method = method,
		Headers = { ["Content-Type"] = "application/json" },
		Body = payload and HttpService:JSONEncode(payload) or nil,
	})

	local decoded = nil
	if response.Body ~= "" then
		local ok, data = pcall(HttpService.JSONDecode, HttpService, response.Body)
		if ok then
			decoded = data
		end
	end

	return response.Success, response.StatusCode, decoded
end

function PartyClient.Sync(accounts, reporterName, target, creditUserId)
	return request("POST", "/sync", {
		key = PartyClient.Key,
		reporter = reporterName,
		accounts = accounts,
		target = target,
		creditUserId = creditUserId,
	})
end

function PartyClient.Join(userId, name, role, reporterName)
	return request("POST", "/join", {
		key = PartyClient.Key,
		userId = userId,
		name = name,
		role = role,
		reporter = reporterName,
	})
end

function PartyClient.Target(userId, target)
	return request("POST", "/target", {
		key = PartyClient.Key,
		userId = userId,
		target = target,
	})
end

function PartyClient.Kill(userId, target)
	return request("POST", "/kill", {
		key = PartyClient.Key,
		userId = userId,
		target = target,
	})
end

function PartyClient.Roster()
	return request("GET", "/roster?key=" .. HttpService:UrlEncode(PartyClient.Key))
end

return PartyClient
