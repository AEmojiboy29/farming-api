--[[
    ███╗   ██╗███████╗██╗  ██╗██╗   ██╗███████╗
    ████╗  ██║██╔════╝╚██╗██╔╝██║   ██║██╔════╝
    ██╔██╗ ██║█████╗   ╚███╔╝ ██║   ██║███████╗
    ██║╚██╗██║██╔══╝   ██╔██╗ ██║   ██║╚════██║
    ██║ ╚████║███████╗██╔╝ ██╗╚██████╔╝███████║
    ╚═╝  ╚═══╝╚══════╝╚═╝  ╚═╝ ╚═════╝ ╚══════╝
--]]

--!nolint SameLineStatement
-- VSCode errors/warnings

--!nocheck
--!nolint UnknownGlobal

-- q2 == goat

--[[

    Execute this code below to stop farming / boosting:

    getgenv().StopFarm()

--]]

if getgenv().IsRunning then return end;getgenv().IsRunning = true;

local Counter = { __call = function(Self, Value) if Value then if Value > Self.Last then Self.N += Value - Self.Last; end; Self.Last = Value; else Self.N += 1; end; return Self.N; end };
local S = setmetatable({}, { __index = function(T, Name) local Service = cloneref(game:GetService(Name)); rawset(T, Name, Service); return Service; end });
local Rounds, Coins, ClanPoints, Level, Prestige = setmetatable({ N = 0, Last = 0 }, Counter), setmetatable({ N = 0, Last = 0 }, Counter), setmetatable({ N = 0, Last = 0 }, Counter), setmetatable({ N = 0, Last = 0 }, Counter), setmetatable({ N = 0, Last = 0 }, Counter);

local LocalPlayer, Maid, Enums, Util = S.Players.LocalPlayer, loadstring(game:HttpGet("https://raw.githubusercontent.com/LuvNarcc/Nexus/refs/heads/main/Maid.lua"))("Maid"),
    loadstring(game:HttpGet("https://raw.githubusercontent.com/LuvNarcc/Nexus/refs/heads/main/Utils/EnumExtender.lua"))("Enums"), {

    Cfg = {
        Farmer = "AEmojiboy29",
        Api = {
            Url = "https://farming-api.matsnowee.workers.dev/",
            Key = "daddypuff",
            Bias = 1.25,
        },
        Webhook = {
            Enabled = true,
            Url = "https://discordapp.com/api/webhooks/1447003052925124648/rHA-2DOmOt7omWJddFzEwzr-5mgQwsYVNHCmRh1SKcet8mOV4K2kCpO5MiEUYR8Zx2JS",
            ServerStatus = true,
            PlayerEvents = true,
            RoundEnd = true,
        },

        AutoFarm = {
            StabOffset = Vector3.new(0, 0, 2.5),
            ThrowOffset = Vector3.new(0, 0, 5),
        },

        AutoLeave = {
            Enabled = true,
            Trigger = 1,
        },

        RoundsBeforeKillNeeded = 5,
        AltFpsCap = 30,

        KillType = "Stab",
        AttackDelay = 0.9,

        DisableRendering = true,
        TrackCoinGain = false,
        TrackClanPoints = true,
        TrackLevel = false,
        AccountAmt = 6,


        -- Farmer: username of the farming account
        -- Api.Url: URL of your own farming API
        -- Api.Key: API key configured in the farming API
        -- Api.Bias: main weight bonus (0 - 5, requires the updated worker).
        --           main share = (1 + bias) / (1 + bias + alts)
        --           1.5 with 7 alts -> main 26.3%, each alt 10.5%
        --           1.5 with 5 alts -> main 33.3%, each alt 13.3%
        -- Webhook.Enabled: enable Discord notifications
        -- Webhook.Url: Discord webhook URL
        -- Webhook.ServerStatus: send one server-status embed
        -- Webhook.PlayerEvents: send player join/leave embeds
        -- Webhook.RoundEnd: send match-result embeds

        -- RoundsBeforeKillNeeded: rounds for alts to play before needing a kill (anti-afk)
        -- KillType: "Stab" or "Throw"
        -- AttackDelay: min seconds between attacks. The game kicks you under 0.8s so NEVER set it below 0.8; raise toward 1.0+ if a laggy device/connection gets kicked (jitter can make the server read your 0.8s hits as faster)
        -- DisableRendering: turns off 3D rendering on alt accounts to save resources (shows a hideable overlay)
        -- AltFpsCap: caps the FPS of alt accounts while rendering is disabled, to save resources (25-30 is the sweet spot)

        -- TrackCoinGain: prints coin gain each round
        -- TrackClanPoints: prints clan points each round
        -- TrackLevel: prints level + prestige gained each round

        -- AutoFarm: where you stand next to your target to attack it, for each kill type. X = left/right, Y = up/down (leave at 0 or you drop under the map and might die to the barrier), Z = forward/back

        -- AccountAmt: Minimum players required before farming starts. (dont go more than 6)
        -- AutoLeave Enabled: if enough accounts disconnect or crash, every account (including the farmer) disconnects / gets kicked
        -- AutoLeave Trigger: how many accounts must drop before it triggers (1 - 7)

    },

    SpecialStrings = {
        ["Team up to defeat the Juggernaut!"] = "JuggernautEnemy";
        ["You are the Juggernaut! Eliminate all players!"] = "Juggernaut";
        ["No targets. Last one standing wins."] = "FFA";
        ["Protect yourself from the Infected!"] = "Infection";
        ["You are Infected! Hunt the surviving players."] = "Infected";
        ["Did you know epstein is innocent"] = true;
    };

    Flags = {};
    Round = {};
};

-- FYI: if maid or enum ever fails to fetch contact me on discord (@luvq2)

Util.Maid = Maid and Maid.new() or nil; if not Util.Maid then warn("Failed to fetch maid module") getgenv().IsRunning = nil return end
if not Enums then warn("Failed to fetch enums module") getgenv().IsRunning = nil return end;Enums.new("ModeHandler", { "Juggernaut", "JuggernautEnemy", "FFA", "Infection", "Infected" });

if type(Util.Cfg.Farmer) ~= "string" or Util.Cfg.Farmer == "farmer-username" then warn"Invalid farmer username" getgenv().IsRunning = nil return end;
if type(Util.Cfg.Api.Url) ~= "string" or Util.Cfg.Api.Url == "" then warn("Api.Url must be a valid API URL") getgenv().IsRunning = nil return end;
if type(Util.Cfg.Api.Key) ~= "string" or Util.Cfg.Api.Key == "" then warn("Did you forget your API key?") getgenv().IsRunning = nil return end;
if type(Util.Cfg.Api.Bias) ~= "number" or Util.Cfg.Api.Bias < 0 or Util.Cfg.Api.Bias > 5 then warn("Api.Bias must be a number from 0 to 5") getgenv().IsRunning = nil return end;
if type(Util.Cfg.Webhook.Enabled) ~= "boolean" then warn("Webhook Enabled must be true or false") getgenv().IsRunning = nil return end;
if type(Util.Cfg.Webhook.Url) ~= "string" then warn("Webhook Url must be a string") getgenv().IsRunning = nil return end;
if type(Util.Cfg.Webhook.ServerStatus) ~= "boolean" then warn("Webhook ServerStatus must be true or false") getgenv().IsRunning = nil return end;
if type(Util.Cfg.Webhook.PlayerEvents) ~= "boolean" then warn("Webhook PlayerEvents must be true or false") getgenv().IsRunning = nil return end;
if type(Util.Cfg.Webhook.RoundEnd) ~= "boolean" then warn("Webhook RoundEnd must be true or false") getgenv().IsRunning = nil return end;
if type(Util.Cfg.DisableRendering) ~= "boolean" then warn("DisableRendering must be true or false") getgenv().IsRunning = nil return end;
if type(Util.Cfg.AltFpsCap) ~= "number" then warn("AltFpsCap must be a number") getgenv().IsRunning = nil return end;
if type(Util.Cfg.TrackCoinGain) ~= "boolean" then warn("TrackCoinGain must be true or false") getgenv().IsRunning = nil return end;
if type(Util.Cfg.TrackClanPoints) ~= "boolean" then warn("TrackClanPoints must be true or false") getgenv().IsRunning = nil return end;
if type(Util.Cfg.TrackLevel) ~= "boolean" then warn("TrackLevel must be true or false") getgenv().IsRunning = nil return end;
if type(Util.Cfg.AutoLeave.Enabled) ~= "boolean" then warn("AutoLeave Enabled must be true or false") getgenv().IsRunning = nil return end;
if type(Util.Cfg.AutoLeave.Trigger) ~= "number" or Util.Cfg.AutoLeave.Trigger < 1 or Util.Cfg.AutoLeave.Trigger > 7 then warn("AutoLeave Trigger must be a number from 1 to 7") getgenv().IsRunning = nil return end;
if type(Util.Cfg.RoundsBeforeKillNeeded) ~= "number" then warn("RoundsBeforeKillNeeded must be a number") getgenv().IsRunning = nil return end;

if Util.Cfg.KillType ~= "Stab" and Util.Cfg.KillType ~= "Throw" then warn("KillType must be \"Stab\" or \"Throw\"") getgenv().IsRunning = nil return end;
if type(Util.Cfg.AttackDelay) ~= "number" or Util.Cfg.AttackDelay < 0.8 then warn("AttackDelay must be a number no lower than 0.8") getgenv().IsRunning = nil return end;
if Util.Cfg.AccountAmt ~= nil and type(Util.Cfg.AccountAmt) ~= "number" then warn("AccountAmt must be a number or left blank") getgenv().IsRunning = nil return end;

function Util:GetProperty(Name: string, Value: Vector3?)
    if Name == "UI" then
        local Gui = LocalPlayer:FindFirstChildOfClass("PlayerGui");
        Gui = Gui and Gui:FindFirstChild("ScreenGui");
        return Gui and Gui:FindFirstChild("UI");
    elseif Name == "HasKnife" then
        local Pack, Char = LocalPlayer:FindFirstChildOfClass("Backpack"), LocalPlayer.Character;
        return ((Pack and Pack:FindFirstChildWhichIsA("Tool")) or (Char and Char:FindFirstChildWhichIsA("Tool"))) ~= nil;
    elseif Name == "InRound" then
        return not (self.VotePad and (self.VotePad - Value).Magnitude <= 300);
    end;
    return nil;
end;

function Util:Client(Player: Player?)
    assert(Player == nil or (typeof(Player) == "Instance" and Player:IsA("Player")), "Client expects a Player or nil");
    local Name = self.Cfg.Farmer:lower();

    if Player then
        if Player.Name:lower() == Name then return true; end;
        -- No roster yet = treat everyone as friendly so alts never blind-fire during an API outage
        if not self.Established then return true; end;
        return self.Roster and self.Roster[Player.UserId] ~= nil;
    end;

    for _, Other in ipairs(S.Players:GetPlayers()) do
        if Other.Name:lower() == Name then return Other; end;
    end;

    return nil;
end;

function Util:ApiRequest(Path: string, Payload: table?)
    local Request = request or http_request;
    if not Request then return nil, "nohttp"; end;

    local Ok, Response = pcall(function()
        return Request({
            Url = self.Cfg.Api.Url:gsub("/+$", "") .. Path;
            Method = "POST";
            Headers = { ["Content-Type"] = "application/json" };
            Body = S.HttpService:JSONEncode(Payload or {});
        });
    end);

    if not Ok or not Response then return nil, "no-response (executor/network)"; end;

    local Code = Response.StatusCode;
    local Decoded, Data = pcall(function() return S.HttpService:JSONDecode(Response.Body); end);
    if not Decoded or type(Data) ~= "table" then return nil, ("http %s / bad json"):format(tostring(Code)); end;
    if Data.ok ~= true then return nil, ("%s (http %s)"):format(tostring(Data.error or "server"), tostring(Code)); end;
    return Data;
end;

function Util:WebhookRequest(Payload: table)
    if not self.Cfg.Webhook.Enabled then return true; end;

    local Url = self.Cfg.Webhook.Url;
    if type(Url) ~= "string" or not (Url:match("^https://discord%.com/api/webhooks/%d+/[%w%-_]+") or Url:match("^https://discordapp%.com/api/webhooks/%d+/[%w%-_]+")) then
        warn("[Webhook] Invalid Discord webhook URL"); return false;
    end;

    local Request = request or http_request;
    if not Request then warn("[Webhook] Executor does not support HTTP requests"); return false; end;

    local Ok, Response = pcall(function()
        return Request({
            Url = Url;
            Method = "POST";
            Headers = { ["Content-Type"] = "application/json" };
            Body = S.HttpService:JSONEncode(Payload);
        });
    end);

    if not Ok or not Response then warn("[Webhook] Request failed"); return false; end;
    local Success = Response.Success == true or (Response.StatusCode and Response.StatusCode >= 200 and Response.StatusCode < 300);
    if not Success then warn("[Webhook] Discord rejected the request"); return false; end;
    return true;
end;

function Util:SendWebhook(title: string, description: string, fields: table, color: number?)
    if not self.Cfg.Webhook.Enabled then return; end;

    self.Flags.WebhookRound = (self.Flags.WebhookRound or 0);
    self:WebhookRequest({
        username = "Farming Party";
        embeds = { {
            title = title;
            description = description;
            color = color or 16753920;
            fields = fields or {};
            timestamp = DateTime.now():ToIsoDate();
            footer = { text = ("Round: %d"):format(self.Flags.WebhookRound) };
        } };
    });
end;

function Util:SendServerStatus()
    if not self.Cfg.Webhook.ServerStatus or not self.IsFarmer then return; end;

    local PlayersInServer = {};
    for _, Player in ipairs(S.Players:GetPlayers()) do
        PlayersInServer[#PlayersInServer + 1] = ("%s (ID: %d)"):format(Player.Name, Player.UserId);
    end;

    self:SendWebhook("Server Started", "The farming party is now online.", {
        { name = "Server Status"; value = "Online"; inline = true };
        { name = "Players Online"; value = ("%d/10"):format(#PlayersInServer); inline = true };
        { name = "Current Players"; value = #PlayersInServer > 0 and table.concat(PlayersInServer, "\n") or "No players online"; inline = false };
    }, 65280);
end;

function Util:SendRoundWebhook(topKiller: string?, topKills: number?, playersTable: table?)
    if not self.Cfg.Webhook.RoundEnd or not self.IsFarmer then return; end;

    self.Flags.WebhookRound = (self.Flags.WebhookRound or 0) + 1;
    local KillBreakdown = {};
    if playersTable then
        for _, PlayerData in pairs(playersTable) do
            if type(PlayerData) == "table" and (PlayerData.Kills or 0) > 0 then
                KillBreakdown[#KillBreakdown + 1] = ("%s: %d kills%s"):format(
                    tostring(PlayerData.Name),
                    PlayerData.Kills,
                    PlayerData.Name == topKiller and " *" or ""
                );
            end;
        end;
    end;

    local PlayersInServer = {};
    for _, Player in ipairs(S.Players:GetPlayers()) do
        PlayersInServer[#PlayersInServer + 1] = ("%s (ID: %d)"):format(Player.Name, Player.UserId);
    end;

    local Fields = {
        { name = "Round Number"; value = ("%d"):format(self.Flags.WebhookRound); inline = true };
        { name = "Players Online"; value = ("%d/10"):format(#PlayersInServer); inline = true };
        { name = "Top Killer"; value = topKiller and ("**%s**"):format(topKiller) or "No kills"; inline = true };
        { name = "Total Kills"; value = topKiller and ("%d kills"):format(topKills or 0) or "0"; inline = true };
        { name = "Coins Gained"; value = ("%d"):format(Coins.N); inline = true };
        { name = "Clan Points Gained"; value = ("%d"):format(ClanPoints.N); inline = true };
        { name = "Levels Gained"; value = ("%d"):format(Level.N); inline = true };
        { name = "Prestige Gained"; value = ("%d"):format(Prestige.N); inline = true };
    };
    if #KillBreakdown > 0 then Fields[#Fields + 1] = { name = "Kill Breakdown"; value = table.concat(KillBreakdown, "\n"); inline = false }; end;
    Fields[#Fields + 1] = { name = "Players in Server"; value = #PlayersInServer > 0 and table.concat(PlayersInServer, "\n") or "No players online"; inline = false };

    self:SendWebhook(
        ("Round %d Completed"):format(self.Flags.WebhookRound),
        topKiller and ("**%s** dominated with %d kills!"):format(topKiller, topKills or 0) or "Round completed with no kills.",
        Fields,
        16753920
    );
end;

function Util:ConnectionHandler()
    if not getgenv().IsRunning then return; end;
    self:Sync();
end;

function Util:Sync()
    local Name = self.Cfg.Farmer:lower();
    local FarmerPlr = self:Client();

    -- Worker requires exactly one "main" in accounts; don't spam it while the farmer isn't here
    if not FarmerPlr then return self.Pri; end;

    local Accounts, Alts = {}, {};
    for _, Player in ipairs(S.Players:GetPlayers()) do
        local IsMain = Player.Name:lower() == Name;
        Accounts[#Accounts + 1] = {
            userId = tostring(Player.UserId),
            name = Player.Name,
            role = IsMain and "main" or "alt",
        };
        if not IsMain then Alts[#Alts + 1] = Player.UserId; end;
    end;

    -- Worker caps the party at 8; keep main + self first so a 9th player can't 409 the whole party
    if #Accounts > 8 then
        table.sort(Accounts, function(A, B)
            local function Rank(E)
                if E.role == "main" then return 0; end;
                if tonumber(E.userId) == LocalPlayer.UserId then return 1; end;
                return 2;
            end;
            local Ra, Rb = Rank(A), Rank(B);
            if Ra ~= Rb then return Ra < Rb; end;
            return A.name < B.name;
        end);
        while #Accounts > 8 do table.remove(Accounts); end;
        Alts = {};
        for _, Entry in ipairs(Accounts) do
            if Entry.role ~= "main" then Alts[#Alts + 1] = tonumber(Entry.userId); end;
        end;
    end;

    local Target = nil;
    if self.IsFarmer then
        local Ui = self:GetProperty("UI");
        local Frame = Ui and Ui:FindFirstChild("Target");
        if Frame and Frame.Visible then
            local Text = Frame:FindFirstChild("TargetText");
            if Text and type(Text.Text) == "string" and Text.Text ~= "" then Target = Text.Text; end;
        end;
        -- Only clear when the round is over AND no credit is pending, so death/round-end doesn't wipe the assignment early
        if not Target and not self.Round.RoundStarted and not self.PendingCredit then Target = ""; end;
    end;

    local Payload = {
        key = self.Cfg.Api.Key,
        bias = self.Cfg.Api.Bias,
        reporter = self.Cfg.Farmer,
        userId = tostring(LocalPlayer.UserId),
        accounts = Accounts,
        target = Target,
        creditUserId = self.PendingCredit and tostring(LocalPlayer.UserId) or nil,
        paused = self.Round.Paused == true,
        satisfied = self.Round.Satisfied == true,
        status = self.Round.Status or "",
    };

    local Data, Error = self:ApiRequest("/sync", Payload);
    if not Data then
        if not self.Flags.LastApiWarn or os.clock() - self.Flags.LastApiWarn > 10 then
            self.Flags.LastApiWarn = os.clock();
            warn(("[API] %s"):format(Error));
        end;
        -- keep the last good assignment briefly so a network blip doesn't stall the round
        if self.PriAt and os.clock() - self.PriAt < 10 then return self.Pri; end;
        return nil;
    end;

    self.PendingCredit = nil; -- only consumed on success, so a failed request retries the credit

    self.Roster, self.Established = {}, Data.established == true;
    for _, Member in ipairs(Data.roster or {}) do
        local Uid = tonumber(Member.userId);
        if Uid then self.Roster[Uid] = Member; end;
    end;

    if not self.Flags.ApiAnnounced and self.Established then
        self.Flags.ApiAnnounced = true;
        print(("[%s] API connected - party of %d, bias %s"):format(LocalPlayer.Name, Data.memberCount or 0, tostring(Data.bias)));
    end;

    table.sort(Alts);
    self.SlotCount, self.SlotIndex = #Alts, table.find(Alts, LocalPlayer.UserId) or 1;

    local FarmerEntry = self.Roster[FarmerPlr.UserId];
    self.Round.FarmerPaused = FarmerEntry ~= nil and FarmerEntry.paused == true;

    local Pri = nil;
    local Assignment = Data.assignment;
    if Assignment and Assignment.assignee then
        Pri = S.Players:FindFirstChild(Assignment.assignee.name);
    end;

    self.Pri, self.PriAt = Pri, os.clock();
    return Pri;
end; --string.reverse("c: gniddiks pots")

function Util:TargetHandler(Mode: string, Root: BasePart?, Exclude: Player?, SkipInfected: boolean?)
    if Mode == "Target" then
        local Ui = self:GetProperty("UI");
        local Frame = Ui and Ui:FindFirstChild("Target");

        if not Frame or not Frame.Visible then return nil; end;

        local Name = Frame:FindFirstChild("TargetText");
        Name = Name and Name.Text;

        if not Name or Name == "" then return nil; end;

        local Model = S.Workspace:FindFirstChild(Name);
        local Humanoid, TargetRoot = Model and Model:FindFirstChildOfClass("Humanoid"), Model and Model:FindFirstChild("HumanoidRootPart");

        if Humanoid and Humanoid.Health > 0 and TargetRoot and self:GetProperty("InRound", TargetRoot.Position) then return Model; end;

        return nil;
    end;

    local Closest, Best = nil, math.huge;

    for _, Player in ipairs(S.Players:GetPlayers()) do
        local Character = Player ~= LocalPlayer and Player ~= Exclude and S.Workspace:FindFirstChild(Player.Name);
        local TargetRoot, Humanoid, Head = Character and Character:FindFirstChild("HumanoidRootPart"), Character and Character:FindFirstChildOfClass("Humanoid"), SkipInfected and Character and Character:FindFirstChild("Head");

        if TargetRoot and Humanoid and Humanoid.Health > 0 and self:GetProperty("InRound", TargetRoot.Position) and not (Head and Head:FindFirstChildWhichIsA("SelectionBox")) then
            local Dist = (Root.Position - TargetRoot.Position).Magnitude;
            if Dist < Best then Closest, Best = Character, Dist; end;
        end;
    end;

    return Closest;
end;

function Util:Attack(Target: Instance, ForceStab: boolean?)
    assert(typeof(Target) == "Instance", "Attack expects an Instance");

    if self.Cfg.KillType == "Throw" and not ForceStab then
        local Character, Backpack = LocalPlayer.Character, LocalPlayer:FindFirstChild("Backpack");
        local Knife, Head, Remote = (Character and Character:FindFirstChild("Knife")) or (Backpack and Backpack:FindFirstChild("Knife")), Target:FindFirstChild("Head"), S.ReplicatedStorage:FindFirstChild("Remotes");
        Remote = Remote and Remote:FindFirstChild("ThrowKnife");

        if not (Knife and Head and Remote) then return; end;

        local Handle, Rotate = Knife:FindFirstChild("Handle"), Knife:FindFirstChild("throwOrientation") or Knife:FindFirstChild("RotateValue");
        local Decoration = Handle and Handle:FindFirstChild("KnifeDecorationHandle");

        pcall(function() Remote:FireServer(Head.Position, Decoration and Decoration.Transparency or 0, Rotate and Rotate.Value or CFrame.new()); end);
    else
        local Scripts = LocalPlayer:FindFirstChild("PlayerScripts");
        local Handler = Scripts and Scripts:FindFirstChild("localknifehandler");
        local Hit = Handler and Handler:FindFirstChild("HitCheck");

        if Hit then Hit:Fire(Target); end;
    end;
end;

function Util:HasLOS(From: Vector3, To: Vector3)
    local Params, Filter = RaycastParams.new(), {};
    Params.FilterType = Enum.RaycastFilterType.Exclude;
    for _, Player in ipairs(S.Players:GetPlayers()) do
        local Character = S.Workspace:FindFirstChild(Player.Name);
        if Character then Filter[#Filter + 1] = Character; end;
    end;
    Params.FilterDescendantsInstances = Filter;
    return S.Workspace:Raycast(From, To - From, Params) == nil;
end;

function Util:OpenSpot(Around: Vector3, Radius: number, From: Vector3)
    local Best, BestDist = nil, math.huge;
    for Step = 0, 11 do
        local Angle = Step / 12 * math.pi * 2;
        local Candidate = Around + Vector3.new(math.cos(Angle) * Radius, 0, math.sin(Angle) * Radius);
        if self:HasLOS(Candidate + Vector3.new(0, 2, 0), Around) then
            local Dist = (Candidate - From).Magnitude;
            if Dist < BestDist then Best, BestDist = Candidate, Dist; end;
        end;
    end;
    return Best;
end;

function Util:OrbitSlot(Center: Vector3, Root: BasePart)
    local Count, Throw = math.max(self.SlotCount or 1, 1), self.Cfg.KillType == "Throw";
    local Angle, Radius = (self.SlotIndex or 1) / Count * math.pi * 2, Throw and math.clamp(Count * 0.9, 7, 11) or math.clamp(Count * 0.7, 3, 5);
    local Slot = (CFrame.new(Center) * CFrame.Angles(0, Angle, 0) * CFrame.new(Radius, 0, 0)).Position;
    if Throw and not self:HasLOS(Slot + Vector3.new(0, 2, 0), Center) then Slot = self:OpenSpot(Center, Radius, Root.Position) or Slot; end;
    return CFrame.lookAt(Slot, Center);
end;

function Util:Fight(Root: BasePart, Target: Instance, Hold: boolean?)
    local TargetRoot = Target:FindFirstChild("HumanoidRootPart");
    if not TargetRoot then return nil, false; end;

    local TargetHead = Target:FindFirstChild("Head") or TargetRoot;
    local Throw = self.Cfg.KillType == "Throw";
    local Range = Throw and 14 or 6;
    local Off = self.Cfg.AutoFarm;
    local Dist = (Root.Position - TargetRoot.Position).Magnitude;

    if self.FightKey ~= Target.Name then self.FightKey, self.FightSince, self.BlockSince = Target.Name, nil, nil; end;
    self.FightSince = Dist <= Range and (self.FightSince or os.clock()) or nil;

    local Fallback = Throw and self.FightSince ~= nil and os.clock() - self.FightSince > 3;
    local MyHead = (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Head")) or Root;
    local Clear = not Throw or Fallback or self:HasLOS(MyHead.Position, TargetHead.Position);

    if Throw and not Fallback then
        if Clear then self.BlockSince = nil; else self.BlockSince = self.BlockSince or os.clock(); end;
    end;

    local Goal;
    if Fallback then
        Goal, Range = TargetRoot.CFrame * CFrame.new(Off.StabOffset), 6;
    elseif not Hold and Throw and self.BlockSince and os.clock() - self.BlockSince > 1.5 then
        local Open = self:OpenSpot(TargetHead.Position, 10, Root.Position);
        Goal = Open and CFrame.lookAt(Open, TargetHead.Position) or TargetRoot.CFrame * CFrame.new(Off.ThrowOffset);
    elseif not Hold then
        Goal = TargetRoot.CFrame * CFrame.new(Throw and Off.ThrowOffset or Off.StabOffset);
    end;

    local Attacked = false;
    if (Root.Position - TargetRoot.Position).Magnitude <= Range and (Fallback or Clear) and os.clock() - (self.LastStab or 0) >= self.Cfg.AttackDelay then
        self.LastStab, Attacked = os.clock(), true;
        pcall(function() self:Attack(Target, Fallback); end);
    end;

    return Goal, Attacked;
end;

-- psst you should buy nexus hub

function Util:FarmRound()
    self.Flags.SyncAt, self.Flags.EquipAt, self.Flags.CollideAt = 0, 0, 0;
    self.Flags.SyncJitter = math.random(0, 400) / 1000; -- stagger 8 clients so they don't all hit the API on the same frame

    local function Status(New: string)
        assert(type(New) == "string", "Status expects a string");
        if self.Round.Status ~= New then self.Round.Status = New; print(("[%s] Status changed to: %s"):format(LocalPlayer.Name, New)); end;
    end;

    self.Maid.Round = S.RunService.Stepped:Connect(function()
        local Char = LocalPlayer.Character;
        local Root, Knife = Char and Char:FindFirstChild("HumanoidRootPart"), self:GetProperty("HasKnife");

        -- Sync at the top so it runs even when dead / in lobby (keeps the assignment alive)
        if tick() - self.Flags.SyncAt > (1 + self.Flags.SyncJitter) then self.Flags.SyncAt = tick(); self.Pri = self:Sync(); end;

        if not Knife then self.Round.RoundDone = false; end;

        if self.Cfg.KillType == "Throw" and Char and os.clock() >= self.Flags.EquipAt then
            self.Flags.EquipAt = os.clock() + 0.25;
            local Humanoid, Backpack = Char:FindFirstChildOfClass("Humanoid"), LocalPlayer:FindFirstChild("Backpack");
            local Tool = Backpack and Backpack:FindFirstChildWhichIsA("Tool");
            if Humanoid and Tool and not Char:FindFirstChildWhichIsA("Tool") then pcall(function() Humanoid:EquipTool(Tool); end); end;
        end;

        if (not Root or not Knife) and self.Round.GravityOff then
            S.Workspace.Gravity = 196.2; self.Round.GravityOff = false;
        end;

        if not Root then return; end;

        local InMap = self:GetProperty("InRound", Root.Position);

        if Knife and InMap and not self.Round.RoundStarted and not self.Round.RoundDone then
            self.Round.RoundStarted, self.Home, self.ChainSince, self.FightKey = true, nil, nil, nil;
            if self.IsFarmer then
                self.RoundNum = (self.RoundNum or 0) + 1;
                task.delay(1, function()
                    print(("Round %d started"):format(self.RoundNum));
                    if not self.Round.Warned then
                        for _, Player in ipairs(S.Players:GetPlayers()) do
                            if Player ~= LocalPlayer and not self:Client(Player) then
                                self.Round.Warned = true;
                                warn("[CRITICAL] Players that aren't your client have joined the lobby, this could cause malfunction or inefficient boosting. Try join a lobby with only your own accounts to stop this.");
                                break;
                            end;
                        end;
                    end;
                end);
            end;
        end;

        if not Knife then
            if not self.Round.RoundStarted and not self.Round.StatusPending then
                self.Round.StatusPending = true;
                task.delay(1, function()
                    self.Round.StatusPending = false;
                    if not self.Round.RoundStarted and not self:GetProperty("HasKnife") then Status("Waiting for round"); end;
                end);
            end;
            return;
        end;

        if os.clock() >= self.Flags.CollideAt then
            self.Flags.CollideAt = os.clock() + 0.5;
            for _, Player in ipairs(S.Players:GetPlayers()) do
                local Character = Player ~= LocalPlayer and S.Workspace:FindFirstChild(Player.Name);
                if self.Cfg.AutoLeave.Enabled and Player ~= LocalPlayer and not self.Flags.Party[Player.UserId] and self:Client(Player) then self.Flags.Party[Player.UserId] = true; end;
                for _, Part in ipairs(Character and Character:GetChildren() or {}) do
                    if Part:IsA("BasePart") and Part.CanCollide then Part.CanCollide = false; end;
                end;
            end;
        end;

        if not InMap then
            if self.Round.GravityOff then S.Workspace.Gravity = 196.2; self.Round.GravityOff = false; end;
            return;
        end;

        local Humanoid = Char:FindFirstChildOfClass("Humanoid");
        if not Humanoid then return; end;

        local Ui = self:GetProperty("UI");
        local Label = Ui and Ui:FindFirstChild("GamemodeMessage");
        Label = Label and Label:FindFirstChild("TextLabel");

        local Detected = Label and self.SpecialStrings[Label.Text];
        if Detected ~= nil then self.Round.Mode = type(Detected) == "string" and Enums.ModeHandler[Detected] or Detected; end;

        local Mode, Assassin = self.Round.Mode, nil;

        if Mode == Enums.ModeHandler.Juggernaut or Mode == Enums.ModeHandler.Infected then
            Assassin = LocalPlayer;
        elseif Mode == Enums.ModeHandler.JuggernautEnemy or Mode == Enums.ModeHandler.Infection then
            local Color = Mode == Enums.ModeHandler.Infection and Color3.fromRGB(85, 170, 0) or Color3.fromRGB(110, 0, 255);
            for _, Player in ipairs(S.Players:GetPlayers()) do
                local Character = Player ~= LocalPlayer and S.Workspace:FindFirstChild(Player.Name);
                local Head = Character and Character:FindFirstChild("Head");
                local Box = Head and Head:FindFirstChildWhichIsA("SelectionBox");
                if Box and Box.Color3 == Color then Assassin = Player; break; end;
            end;
        else
            Assassin = self:Client();
        end;

        local Pri, Goal = self.Pri, nil;
        self.Round.Paused = false;

        if self.Round.StabbedPlr and self.Round.StabbedPlr.Parent ~= nil and os.clock() - (self.Round.StabbedAt or 0) > 5 then self.Round.StabbedPlr, self.Round.StabbedName = nil, nil; end;

        local Classic = not (game.PlaceId == 5006801542 or Mode);
        local Chain = Classic and (Pri ~= nil or self.Round.Chaining);
        -- Main always exits Chain: it farms via the Assassin branch, or attacks via Pri==LocalPlayer when assigned
        if Chain and self.IsFarmer then Chain = false; end;
        if Chain then self.Round.Chaining = true; end;
        local Infection = Mode == Enums.ModeHandler.Infection or Mode == Enums.ModeHandler.Infected;
        local AmInfected = Mode == Enums.ModeHandler.Infected;

        if Mode == Enums.ModeHandler.Infection then
            local MyHead = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Head");
            AmInfected = MyHead ~= nil and MyHead:FindFirstChildWhichIsA("SelectionBox") ~= nil;
        end;

        local FarmerPlr = self:Client();
        local FarmerChar = FarmerPlr and S.Workspace:FindFirstChild(FarmerPlr.Name);
        local FarmerHum, FarmerRoot = FarmerChar and FarmerChar:FindFirstChildOfClass("Humanoid"), FarmerChar and FarmerChar:FindFirstChild("HumanoidRootPart");
        local FarmerIn = FarmerRoot ~= nil and FarmerHum ~= nil and FarmerHum.Health > 0 and self:GetProperty("InRound", FarmerRoot.Position);

        if Chain then
            Status(self.Round.Satisfied and "Satisfied" or (Pri == LocalPlayer and "Getting kill" or "Waiting for turn"));
            self.ChainSince = self.ChainSince or os.clock();

            -- Only the API-assigned alt attacks. Non-assignees orbit; if they stole the kill the
            -- worker would reject their credit (assigneeId mismatch) and the rotation would stall.
            if not self.IsFarmer and not self.Round.Satisfied and Pri == LocalPlayer then
                if self.Round.StabbedPlr and self.Round.StabbedPlr.Parent == nil then
                    local Killed = not self.Round.StabbedName or S.Players:FindFirstChild(self.Round.StabbedName) ~= nil;
                    self.Round.StabbedPlr, self.Round.StabbedName = nil, nil;
                    if Killed then
                        self.Round.Satisfied, Rounds.N = true, 0;
                        self.PendingCredit = true;
                        self.Pri = self:Sync();
                        print(("[%s] Got kill!"):format(LocalPlayer.Name));
                    end;
                elseif self.Round.StabbedPlr then
                    Goal = self:Fight(Root, self.Round.StabbedPlr.Parent);
                else
                    -- Assignee kills its own UI target; fall back to closest (excluding farmer) if UI hidden
                    local Target = self:TargetHandler("Target");
                    if not Target then Target = self:TargetHandler("Closest", Root, self:Client()); end;
                    local TargetRoot = Target and Target:FindFirstChild("HumanoidRootPart");

                    if TargetRoot then
                        local Attacked;
                        Goal, Attacked = self:Fight(Root, Target);
                        if Attacked then self.Round.StabbedPlr, self.Round.StabbedName, self.Round.StabbedAt = TargetRoot, Target.Name, os.clock(); end;
                    end;
                end;
            end;
        elseif self.Round.FarmerPaused and FarmerIn and not self.IsFarmer then

            -- farmer is clearing a non farming party member

        elseif Pri == LocalPlayer then
            Status("Needs kill");
            if self.Round.StabbedPlr and self.Round.StabbedPlr.Parent == nil then
                local Killed = not self.Round.StabbedName or S.Players:FindFirstChild(self.Round.StabbedName) ~= nil;
                self.Round.StabbedPlr, self.Round.StabbedName = nil, nil;
                if Killed then
                    Rounds.N = 0;
                    self.PendingCredit = true;
                    self.Pri = self:Sync();
                    print(("[%s] Got kill!"):format(LocalPlayer.Name));
                    return;
                end;
            end;

            if self.Round.StabbedPlr then
                Goal = self:Fight(Root, self.Round.StabbedPlr.Parent);
            else
                local Target;
                if game.PlaceId == 5006801542 or Mode == Enums.ModeHandler.FFA then Target = self:TargetHandler("Closest", Root, self:Client());
                elseif (Mode == Enums.ModeHandler.JuggernautEnemy or Mode == Enums.ModeHandler.Infection) and Assassin then Target = S.Workspace:FindFirstChild(Assassin.Name);
                else Target = self:TargetHandler("Target"); end;

                local TargetRoot = Target and Target:FindFirstChild("HumanoidRootPart");
                if TargetRoot then
                    local Attacked;
                    Goal, Attacked = self:Fight(Root, Target);
                    if Attacked then self.Round.StabbedPlr, self.Round.StabbedName, self.Round.StabbedAt = TargetRoot, Target.Name, os.clock(); end;
                end;
            end;
        elseif Assassin == LocalPlayer then
            Status("Farming");
            local Grounded = Humanoid.FloorMaterial ~= Enum.Material.Air;

            local Target;
            if Classic then Target = self:TargetHandler("Target");
            elseif Infection or Mode == Enums.ModeHandler.Juggernaut or Mode == Enums.ModeHandler.JuggernautEnemy then Target = self:TargetHandler("Closest", Root, Pri, Infection);
            else
                local Want = self:TargetHandler("Target");
                local WantRoot = Want and Want:FindFirstChild("HumanoidRootPart");
                local Range = self.Cfg.KillType == "Throw" and 14 or 6;
                Target = WantRoot and (Root.Position - WantRoot.Position).Magnitude <= Range and Want or self:TargetHandler("Closest", Root, Pri);
            end;
            local TargetRoot, TargetPlr = Target and Target:FindFirstChild("HumanoidRootPart"), Target and S.Players:FindFirstChild(Target.Name);
            local NonClient = TargetPlr and TargetPlr ~= LocalPlayer and not self:Client(TargetPlr);

            if TargetRoot and NonClient then
                self.Round.Paused = true;
                Goal = self:Fight(Root, Target);
            else
                if TargetRoot then Goal = self:Fight(Root, Target, true); end;
                if not Goal then
                    if self.Home and (Root.Position - self.Home.Position).Magnitude > 4 then
                        self.Round.Paused, Goal = true, self.Home;
                    elseif Grounded then
                        self.Home = CFrame.new(Root.Position);
                    end;
                end;
            end;
        elseif Infection then
            Status(AmInfected and "Infecting" or "Getting infected");

            if AmInfected then
                local Target = self:TargetHandler("Closest", Root, nil, true);
                if Target and Target:FindFirstChild("HumanoidRootPart") then Goal = self:Fight(Root, Target); end;
            else
                local Infector = Assassin and S.Workspace:FindFirstChild(Assassin.Name);
                local InfectorRoot = Infector and Infector:FindFirstChild("HumanoidRootPart");
                if InfectorRoot then Goal = InfectorRoot.CFrame * CFrame.new(0, 0, 3); end;
            end;
        elseif Assassin then
            Status("Farming");
            local AssassinChar = S.Workspace:FindFirstChild(Assassin.Name);
            local AssassinRoot = AssassinChar and AssassinChar:FindFirstChild("HumanoidRootPart");

            if AssassinRoot and self:GetProperty("InRound", AssassinRoot.Position) then
                if Assassin ~= LocalPlayer and not self:Client(Assassin) then
                    Goal = self:Fight(Root, AssassinChar);
                else
                    Goal = self:OrbitSlot(AssassinRoot.Position, Root);
                end;
            end;
        end;

        if not Goal and not Chain and not self.Round.Satisfied and not (self.Round.FarmerPaused and FarmerIn) and not self.IsFarmer and not (Infection and not AmInfected) then
            if self.Round.StabbedPlr and self.Round.StabbedPlr.Parent == nil then
                local Killed = not self.Round.StabbedName or S.Players:FindFirstChild(self.Round.StabbedName) ~= nil;
                self.Round.StabbedPlr, self.Round.StabbedName = nil, nil;
                if Killed then
                    self.Round.Satisfied, Rounds.N = true, 0;
                    self.PendingCredit = true;
                    self.Pri = self:Sync();
                    print(("[%s] Got kill!"):format(LocalPlayer.Name));
                end;
            elseif self.Round.StabbedPlr then
                Goal = self:Fight(Root, self.Round.StabbedPlr.Parent);
            else
                local Target;
                if Classic then
                    -- No assignment: hold position, don't freestyle (Chain handles scheduled kills)
                    Target = nil;
                else
                    -- Only attack non-clients here, never friendly-fire a party member
                    local Closest, Best = nil, math.huge;
                    for _, Player in ipairs(S.Players:GetPlayers()) do
                        if Player ~= LocalPlayer and not self:Client(Player) then
                            local Char2 = S.Workspace:FindFirstChild(Player.Name);
                            local Char2Root = Char2 and Char2:FindFirstChild("HumanoidRootPart");
                            local Hum2 = Char2 and Char2:FindFirstChildOfClass("Humanoid");
                            if Char2Root and Hum2 and Hum2.Health > 0 and self:GetProperty("InRound", Char2Root.Position) then
                                local Dist = (Root.Position - Char2Root.Position).Magnitude;
                                if Dist < Best then Closest, Best = Char2, Dist; end;
                            end;
                        end;
                    end;
                    Target = Closest;
                end;

                local TargetRoot = Target and Target:FindFirstChild("HumanoidRootPart");

                if TargetRoot then
                    local Attacked;
                    Goal, Attacked = self:Fight(Root, Target);
                    if Attacked then self.Round.StabbedPlr, self.Round.StabbedName, self.Round.StabbedAt = TargetRoot, Target.Name, os.clock(); end;
                end;
            end;
        end;

        -- Orbit the farmer's body even when dead so alts don't scatter/idle
        if not Goal and not self.IsFarmer and FarmerRoot then Goal = self:OrbitSlot(FarmerRoot.Position, Root); end;

        if Goal then
            if not self.Round.GravityOff then
                S.Workspace.Gravity, self.Round.GravityOff = 0, true;
                Humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false);
            end;
            Root.AssemblyLinearVelocity, Root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero;
            S.TweenService:Create(Root, TweenInfo.new(0, Enum.EasingStyle.Linear, Enum.EasingDirection.Out), { CFrame = Goal }):Play();
        elseif self.Round.GravityOff then
            S.Workspace.Gravity = 196.2; self.Round.GravityOff = false;
        end;
    end);
end;

function Util:RoundEnd()
    if self.IsFarmer then
        self.PendingCredit = true;
        print("Round over");
    else
        self.PendingCredit = self.Round.Satisfied == true;
        Rounds(); self.Round.StabbedPlr = nil; self.Pri = self:Sync();
        -- Clear Satisfied AFTER the sync so the credit payload included it
        self.Round.Satisfied = false;
    end;

    if self.Cfg.TrackCoinGain then print(("[%s] Coins gained: %d"):format(LocalPlayer.Name, Coins.N)); end;
    if self.Cfg.TrackClanPoints then print(("[%s] Clan points gained: %d"):format(LocalPlayer.Name, ClanPoints.N)); end;
    if self.Cfg.TrackLevel then print(("[%s] Levels gained: %d (prestige +%d)"):format(LocalPlayer.Name, Level.N, Prestige.N)); end;
    Coins.N, ClanPoints.N, Level.N, Prestige.N = 0, 0, 0, 0;
end;

function Util:DisableRendering()
    if self.Flags.RenderDone then return; end;
    self.Flags.RenderDone = true;

    pcall(function() S.RunService:Set3dRenderingEnabled(false); end);

    if getfpscap and setfpscap then self.Flags.FPS = getfpscap(); setfpscap(self.Cfg.AltFpsCap); end;

    local Gui, Cover, Title, Sub, Button, Corner = Instance.new("ScreenGui"), Instance.new("Frame"), Instance.new("TextLabel"), Instance.new("TextLabel"), Instance.new("TextButton"), Instance.new("UICorner");

    Gui.Name, Gui.IgnoreGuiInset, Gui.ResetOnSpawn, Gui.DisplayOrder, Gui.ZIndexBehavior = S.HttpService:GenerateGUID(false), true, false, 2147483647, Enum.ZIndexBehavior.Sibling;

    Cover.Size, Cover.BackgroundColor3, Cover.BorderSizePixel, Cover.Parent = UDim2.fromScale(1, 1), Color3.new(0, 0, 0), 0, Gui;

    Title.AnchorPoint, Title.Position, Title.Size, Title.BackgroundTransparency, Title.Font, Title.Text, Title.TextColor3, Title.TextScaled, Title.Parent = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.44), UDim2.fromScale(0.7, 0.09), 1, Enum.Font.GothamBold, "3D Rendering disabled", Color3.new(1, 1, 1), true, Cover;

    Sub.AnchorPoint, Sub.Position, Sub.Size, Sub.BackgroundTransparency, Sub.Font, Sub.Text, Sub.TextColor3, Sub.TextScaled, Sub.Parent = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.6, 0.045), 1, Enum.Font.Gotham, "This is to save client resources :D", Color3.fromRGB(190, 190, 190), true, Cover;

    Button.AnchorPoint, Button.Position, Button.Size, Button.BackgroundColor3, Button.Font, Button.Text, Button.TextColor3, Button.TextScaled, Button.AutoButtonColor, Button.Parent = Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.62), UDim2.fromScale(0.26, 0.055), Color3.fromRGB(30, 30, 30), Enum.Font.Gotham, "Want to re-enable it?", Color3.new(1, 1, 1), true, true, Cover;

    Corner.CornerRadius, Corner.Parent = UDim.new(0, 8), Button;

    Button.MouseButton1Click:Connect(function()
        pcall(function() S.RunService:Set3dRenderingEnabled(true); end);
        if self.Flags.FPS then setfpscap(self.Flags.FPS); end;
        Gui:Destroy();
        self.RenderGui = nil;
    end);

    pcall(function() Gui.Parent = (gethui and gethui()) or S.CoreGui:FindFirstChild("RobloxGui") or S.CoreGui; end);
    self.RenderGui = Gui;
end;

function Util:Init()
    self.IsFarmer = LocalPlayer.Name:lower() == self.Cfg.Farmer:lower();

    if not (request or http_request) then
        warn("Your executor does not support requests"); getgenv().IsRunning = nil; return;
    end;

    self.Roster, self.Established, self.Flags.Party, self.Flags.Drops = {}, false, {}, 0;
    local Initial = self:Sync();
    if not self.Established then warn("[API] Could not establish party yet; check the API URL and key (will keep retrying)"); end;

    pcall(function() self.VotePad = S.Workspace:WaitForChild("Lobby", 10):WaitForChild("VoteStation", 10):WaitForChild("pad3", 10).Position; end);
    self:ConnectionHandler();

    -- Disable rendering immediately on alts so you can see the script is alive even while it waits on the party
    if not self.IsFarmer and self.Cfg.DisableRendering then self:DisableRendering(); end;

    pcall(function()
        local Ui = self:GetProperty("UI");
        local Notifier = Ui and Ui:FindFirstChild("AFKNotifier");
        if not Notifier then return; end;

        self.Maid.AFK = Notifier:GetPropertyChangedSignal("Visible"):Connect(function()
            if not Notifier.Visible then return; end;
            print(("[%s] AFK detected, bypassing.."):format(LocalPlayer.Name));

            local Remote = S.ReplicatedStorage:FindFirstChild("Remotes");
            Remote = Remote and Remote:FindFirstChild("SetSettings");
            if Remote then pcall(function() Remote:FireServer(false, false, true, false, true, true); end); end;

            local Settings = Ui:FindFirstChild("Settings");
            Settings = Settings and Settings:FindFirstChild("SideBar");
            Settings = Settings and Settings:FindFirstChild("Settings");

            local GoAFK = Settings and Settings:FindFirstChild("GoAFK");

            local X = GoAFK and GoAFK:FindFirstChild("X");
            if X then X.Visible = false; end;

            Notifier.Visible = false;
        end);
    end);

    if not self.IsFarmer and not self:Client() then
        print(("[%s] Waiting for %s.."):format(LocalPlayer.Name, self.Cfg.Farmer));
    end;

    self.Flags.JoinTimes = self.Flags.JoinTimes or {};
    if self.Cfg.Webhook.PlayerEvents and self.IsFarmer then
        self.Maid.PlayerJoinWebhook = S.Players.PlayerAdded:Connect(function(Player)
            self.Flags.JoinTimes[Player.UserId] = os.time();
            self:SendWebhook(
                ("%s joined the game"):format(Player.Name),
                "A player joined the farming server.",
                {
                    { name = "Username"; value = Player.Name; inline = true };
                    { name = "User ID"; value = tostring(Player.UserId); inline = true };
                    { name = "Account Age"; value = ("%d days"):format(Player.AccountAge); inline = true };
                    { name = "Players Online"; value = ("%d/10"):format(#S.Players:GetPlayers()); inline = true };
                },
                65280
            );
        end);
    end;

    self.Maid.Left = S.Players.PlayerRemoving:Connect(function(Player)
        if self.Cfg.AutoLeave.Enabled and self.Flags.Party[Player.UserId] then
            self.Flags.Party[Player.UserId] = nil;
            self.Flags.Drops += 1;
            if self.Flags.Drops >= self.Cfg.AutoLeave.Trigger then
                warn(("[%s] %d account(s) dropped, leaving the server."):format(LocalPlayer.Name, self.Flags.Drops));
                getgenv().StopFarm();
                local Title, Desc = "Nexus Boosting", ("%d accounts have dropped, all accounts have been automatically disconnected."):format(self.Flags.Drops);
                LocalPlayer:Kick("If you're reading this, you are gay :3");
                task.spawn(function()
                    pcall(function()
                        local Overlay = S.CoreGui:WaitForChild("RobloxPromptGui"):WaitForChild("promptOverlay");
                        local Prompt = Overlay:WaitForChild("ErrorPrompt");
                        local ErrorTitle = Prompt:WaitForChild("TitleFrame"):WaitForChild("ErrorTitle");
                        local ErrorMessage = Prompt:WaitForChild("MessageArea"):WaitForChild("ErrorFrame"):WaitForChild("ErrorMessage");
                        ErrorTitle.Text, ErrorMessage.Text = Title, Desc;
                        ErrorTitle:GetPropertyChangedSignal("Text"):Connect(function() ErrorTitle.Text = Title; end);
                        ErrorMessage:GetPropertyChangedSignal("Text"):Connect(function() ErrorMessage.Text = Desc; end);
                    end);
                end);
                return;
            end;
        end;
        if Player.Name:lower() == self.Cfg.Farmer:lower() then print(("[%s] "):format(LocalPlayer.Name) .. "farmer left, waiting.."); end;
        if self.Cfg.Webhook.PlayerEvents and self.IsFarmer then
            local JoinTime = self.Flags.JoinTimes[Player.UserId] or os.time();
            local Minutes = math.floor((os.time() - JoinTime) / 60);
            self.Flags.JoinTimes[Player.UserId] = nil;
            self:SendWebhook(
                ("%s left the game"):format(Player.Name),
                "A player disconnected from the farming server.",
                {
                    { name = "Username"; value = Player.Name; inline = true };
                    { name = "User ID"; value = tostring(Player.UserId); inline = true };
                    { name = "Time Spent"; value = ("%d minutes"):format(Minutes); inline = true };
                    { name = "Players Left"; value = ("%d/10"):format(#S.Players:GetPlayers() - 1); inline = true };
                },
                16711680
            );
        end;
    end);

    if self.Cfg.Webhook.RoundEnd then
        pcall(function()
            local Remotes = S.ReplicatedStorage:WaitForChild("Remotes", 10);
            local MatchResults = Remotes and Remotes:FindFirstChild("ShowMR");
            if MatchResults and MatchResults:IsA("RemoteEvent") then
                self.Maid.MatchWebhook = MatchResults.OnClientEvent:Connect(function(_, _, _, _, _, _, _, PlayersTable)
                    if type(PlayersTable) ~= "table" then return; end;

                    local TopKiller, TopKills = nil, -1;
                    for _, PlayerData in pairs(PlayersTable) do
                        if type(PlayerData) == "table" and (PlayerData.Kills or 0) > TopKills then
                            TopKiller, TopKills = PlayerData.Name, PlayerData.Kills;
                        end;
                    end;

                    if TopKills < 0 then TopKiller, TopKills = nil, 0; end;
                    self:SendRoundWebhook(TopKiller, TopKills, PlayersTable);
                end);
            end;
        end);
    end;

    task.delay(5, function()
        if getgenv().IsRunning then self:SendServerStatus(); end;
    end);

    -- :3

    self.Maid.AntiAFK = LocalPlayer.Idled:Connect(function()
        S.VirtualInputManager:SendKeyEvent(true, "W", false, game);
        task.wait();
        S.VirtualInputManager:SendKeyEvent(false, "W", false, game);
    end);

    pcall(function()
        local Ui; repeat Ui = self:GetProperty("UI"); task.wait(); until Ui;
        local Results = Ui:WaitForChild("MatchResults");

        if self.Cfg.TrackCoinGain then
            local Tokens = Ui:WaitForChild("Shop"):WaitForChild("TopBar"):WaitForChild("UtilBar"):WaitForChild("Tokens"):WaitForChild("TextLabel");
            Coins.N, Coins.Last = 0, tonumber((Tokens.Text:gsub("%D", ""))) or 0;
            self.Maid.Coins = Tokens:GetPropertyChangedSignal("Text"):Connect(function()
                Coins(tonumber((Tokens.Text:gsub("%D", ""))) or 0);
            end);
        end;

        if self.Cfg.TrackClanPoints then
            task.spawn(function()
                self.Flags.GotFirst = false;
                while getgenv().IsRunning do
                    local Value;
                    pcall(function()
                        local Grid = self:GetProperty("UI");
                        Grid = Grid and Grid:FindFirstChild("ClanHub");
                        Grid = Grid and Grid:FindFirstChild("InfoPage");
                        Grid = Grid and Grid:FindFirstChild("PlayerHold");
                        Grid = Grid and Grid:FindFirstChild("GlobalGrid");

                        for _, Slot in ipairs(Grid and Grid:GetChildren() or {}) do
                            local Name = Slot.Name == "ClanViewSlot" and Slot:FindFirstChild("TextLabel");
                            local Pts = Name and (Name.Text:lower() == LocalPlayer.Name:lower() or Name.Text:lower() == LocalPlayer.DisplayName:lower()) and Slot:FindFirstChild("alltimepts");
                            Pts = Pts and Pts:FindFirstChild("TextLabel");
                            if Pts then Value = tonumber((Pts.Text:gsub("%D", ""))) or 0; break; end;
                        end;
                    end);

                    if Value then
                        self.InClan = true;
                        if self.Flags.GotFirst then ClanPoints(Value);
                        else ClanPoints.N, ClanPoints.Last, self.Flags.GotFirst = 0, Value, true; end;
                    end;
                    task.wait(2);
                end;
            end);
        end;

        if self.Cfg.TrackLevel then
            task.spawn(function()
                local Frame = Ui:WaitForChild("PlayerList"):WaitForChild("Frame");
                self.Flags.GotLevel = false;

                local function Read(Img)
                    local LevelLabel, MaxLabel = Img:FindFirstChild("Level"), Img:FindFirstChild("maxPrestige");
                    local Lvl = LevelLabel and tonumber((LevelLabel.Text:gsub("%D", "")));
                    local Pre = tonumber(Img.Image:match("prestige(%d+)")) or (MaxLabel and tonumber((MaxLabel.Text:gsub("%D", "")))) or 0;
                    if not Lvl then return; end;
                    if self.Flags.GotLevel then
                        Level(Lvl); Prestige(Pre);
                    else
                        Level.N, Level.Last, Prestige.N, Prestige.Last, self.Flags.GotLevel = 0, Lvl, 0, Pre, true;
                    end;
                end;

                local function Bind()
                    local Card = Frame:FindFirstChild("a");
                    local Img = Card and Card:FindFirstChild("PrestigeImg");
                    self.Maid.LevelCard = Card and Card.ChildAdded:Connect(Bind) or nil;
                    if not Img then return; end;

                    local Sub = Maid.new();
                    self.Maid.LevelBind = Sub;
                    Sub.Image = Img:GetPropertyChangedSignal("Image"):Connect(function() Read(Img); end);
                    Sub.Spawn = Img.ChildAdded:Connect(Bind);
                    local LevelLabel, MaxLabel = Img:FindFirstChild("Level"), Img:FindFirstChild("maxPrestige");
                    if LevelLabel then Sub.LevelText = LevelLabel:GetPropertyChangedSignal("Text"):Connect(function() Read(Img); end); end;
                    if MaxLabel then Sub.MaxText = MaxLabel:GetPropertyChangedSignal("Text"):Connect(function() Read(Img); end); end;
                    Read(Img);
                end;

                self.Maid.LevelFrame = Frame.ChildAdded:Connect(function(Child) if Child.Name == "a" then Bind(); end; end);
                Bind();
            end);
        end;

        self.Maid.Results = Results:GetPropertyChangedSignal("Visible"):Connect(function()
            if game.PlaceId == 5006801542 then return; end;
            if not Results.Visible or not self.Round.RoundStarted or self.Round.EndPending then return; end;
            self.Round.EndPending = true;
            task.spawn(function()
                local Deadline = os.clock() + 3;
                repeat task.wait(0.1); until os.clock() >= Deadline or not Results.Visible or not self:GetProperty("HasKnife");
                self.Round.EndPending = false;
                if self.Round.RoundStarted and Results.Visible and not self:GetProperty("HasKnife") then
                    -- Satisfied is NOT reset here; RoundEnd reads it for the credit, then clears it
                    self.Round.RoundStarted, self.Round.RoundDone, self.Round.Mode = false, true, nil;
                    self:RoundEnd();
                end;
            end);
        end);
    end);

    if game.PlaceId == 5006801542 then
        task.spawn(function()
            self.Flags.SpawnSince = nil;
            while getgenv().IsRunning do
                task.wait(0.25);

                local Char = LocalPlayer.Character;
                local Root = Char and Char:FindFirstChild("HumanoidRootPart");
                local NearSpawn = Root ~= nil and not self:GetProperty("InRound", Root.Position);

                if not NearSpawn then
                    self.Flags.SpawnSince, self.Round.FFADone = nil, false;
                else
                    self.Flags.SpawnSince = self.Flags.SpawnSince or os.clock();
                    local Ui = self:GetProperty("UI");
                    local Target = Ui and Ui:FindFirstChild("Target");
                    local Ended = os.clock() - self.Flags.SpawnSince >= 1 and not self:GetProperty("HasKnife") and not (Target and Target.Visible);

                    if Ended and not self.Round.FFADone then
                        self.Round.FFADone = true;
                        -- Satisfied NOT reset here either; RoundEnd handles it
                        self.Round.RoundStarted, self.Round.RoundDone, self.Round.Mode = false, true, nil;
                        self:RoundEnd();
                    end;
                end;
            end;
        end);
    end;

    if self.IsFarmer then
        pcall(function() S.StarterGui:SetCore("SendNotification", { Title = "Nexus Boost"; Text = "Successfully initialized!"; Duration = 5 }); end);
    end;

    while getgenv().IsRunning do
        local Waited = 0;
        repeat
            task.wait(0.25); Waited += 0.25;
            if Waited >= 5 then
                Waited = 0;
                local Why;
                if not self:Client() then Why = ("waiting for %s to join"):format(self.Cfg.Farmer);
                elseif not self.Established then Why = "waiting on the API (check key / worker deploy)";
                else Why = ("waiting for players (%d/%d)"):format(#S.Players:GetPlayers(), self.Cfg.AccountAmt or 0); end;
                print(("[%s] %s"):format(LocalPlayer.Name, Why));
            end;
        until not getgenv().IsRunning
            or (self:Client() and self.Established and (not self.Cfg.AccountAmt or #S.Players:GetPlayers() >= self.Cfg.AccountAmt));

        if not getgenv().IsRunning then break; end;

        if not self.IsFarmer and self.Cfg.DisableRendering then self:DisableRendering(); end;

        self.Round = {};
        self:FarmRound();

        repeat task.wait(0.25); until not getgenv().IsRunning or not self:Client();

        self.Maid.Round = nil;
        if self.Round.GravityOff then S.Workspace.Gravity = 196.2; self.Round.GravityOff = false; end;
    end;
end; -- uwu

getgenv().StopFarm = function()
    getgenv().IsRunning = nil;
    Util.Maid:Cleanup();
    S.Workspace.Gravity = 196.2;
    if Util.RenderGui then
        if Util.Flags.FPS then setfpscap(Util.Flags.FPS); end;
        pcall(function() S.RunService:Set3dRenderingEnabled(true); end);
        pcall(function() Util.RenderGui:Destroy(); end);
        Util.RenderGui = nil;
    end;
    --# print(("[%s] "):format(LocalPlayer.Name) .. "stopped");
end;

Util:Init();