-- VanillaChallenges+ - vanilla challenges 1-20 on Gold Stake with one twist each

local function m(id) return G.GAME and G.GAME.modifiers and G.GAME.modifiers[id] end

local SUITS = { 'S', 'H', 'D', 'C' }
local RANKS = { '2', '3', '4', '5', '6', '7', '8', '9', 'T', 'J', 'Q', 'K', 'A' }

--============================================================
-- Economy hooks (3 / 12)
--============================================================

local vcp_play = G.FUNCS.play_cards_from_highlighted
G.FUNCS.play_cards_from_highlighted = function(e)
    local cost = m('vcp_hand_cost')
    if cost then ease_dollars(-cost) end
    return vcp_play(e)
end

local vcp_reroll = G.FUNCS.reroll_shop
G.FUNCS.reroll_shop = function(e)
    if m('vcp_hyperinflation') then
        G.GAME.inflation = G.GAME.inflation + 1
        G.E_MANAGER:add_event(Event({ func = function()
            for _, v in pairs(G.I.CARD) do
                if v.set_cost then v:set_cost() end
            end
            return true
        end }))
    end
    return vcp_reroll(e)
end

--============================================================
-- Hand legality (17)
--============================================================

local vcp_debuff_hand = Blind.debuff_hand
function Blind:debuff_hand(cards, hand, handname, check)
    if vcp_debuff_hand(self, cards, hand, handname, check) then return true end
    if m('vcp_five_cards') and #cards < 5 then return true end
    return false
end

local vcp_debuff_text = Blind.get_loc_debuff_text
function Blind:get_loc_debuff_text()
    local text = vcp_debuff_text(self)
    if m('vcp_five_cards') and (not text or text == '') then return localize('k_vcp_five_cards') end
    return text
end

--============================================================
-- Ceremonial Dagger (4)
--============================================================

local vcp_calc_joker = Card.calculate_joker
function Card:calculate_joker(context, ...)
    local eff, post = vcp_calc_joker(self, context, ...)
    if m('vcp_follow_through') and context and context.setting_blind
        and not context.blueprint and not context.retrigger_joker
        and self.ability and self.ability.name == 'Ceremonial Dagger'
        and not self.getting_sliced and not self.vcp_second_cut and G.jokers then
        local cards, pos = G.jokers.cards, nil
        for i = 1, #cards do
            if cards[i] == self then pos = i; break end
        end
        if pos and cards[pos + 2] then
            self.vcp_second_cut = true
            cards[pos], cards[pos + 1] = cards[pos + 1], cards[pos]
            pcall(vcp_calc_joker, self, context, ...)
            cards[pos], cards[pos + 1] = cards[pos + 1], cards[pos]
            self.vcp_second_cut = nil
        end
        for i = 1, 2 do
            local cut = pos and cards[pos + i]
            if cut and cut.getting_sliced then cut.vcp_dagger_cut = true end
        end
    end
    return eff, post
end

if SMODS.is_eternal then
    local vcp_is_eternal = SMODS.is_eternal
    function SMODS.is_eternal(card, trigger)
        if m('vcp_follow_through') and card and (card.vcp_dagger_cut
            or (type(trigger) == 'table' and trigger.ability
                and trigger.ability.name == 'Ceremonial Dagger')) then
            return false
        end
        return vcp_is_eternal(card, trigger)
    end
end

local vcp_calc_retriggers = SMODS.calculate_retriggers
function SMODS.calculate_retriggers(card, context, _ret)
    local ret = vcp_calc_retriggers(card, context, _ret)
    if m('vcp_follow_through') and context and context.joker_main
        and card and card.ability and card.ability.name == 'Ceremonial Dagger'
        and SMODS.insert_repetitions then
        SMODS.insert_repetitions(ret, { repetitions = 1, message = localize('k_again_ex') },
            card, 'joker_retrigger')
    end
    return ret
end

--============================================================
-- Stickers and Seals (8 / 20)
--============================================================

local vcp_set_perishable = Card.set_perishable
function Card:set_perishable(_perishable)
    if m('vcp_eternal_perishable') and _perishable and self.ability.eternal
        and self.config.center.perishable_compat then
        self.ability.perishable = true
        self.ability.perish_tally = G.GAME.perishable_rounds or 5
        return
    end
    return vcp_set_perishable(self, _perishable)
end

local vcp_set_eternal = Card.set_eternal
function Card:set_eternal(_eternal)
    if m('vcp_eternal_perishable') and self.ability.perishable
        and self.config.center.eternal_compat then
        self.ability.eternal = _eternal
        return
    end
    return vcp_set_eternal(self, _eternal)
end

SMODS.Sticker:take_ownership('perishable', {
    draw = function(self, card)
        local my = card.ability.eternal and m('vcp_eternal_perishable') and card.T.h * 80 / 190 or nil
        local sprite = G.shared_stickers[self.key]
        sprite.role.draw_major = card
        sprite:draw_shader('dissolve', nil, nil, nil, card.children.center, nil, nil, nil, my)
        sprite:draw_shader('voucher', nil, card.ARGS.send_to_shader, nil, card.children.center, nil, nil, nil, my)
    end,
}, true)

local vcp_set_seal = Card.set_seal
function Card:set_seal(_seal, silent, immediate)
    if _seal and m('vcp_no_seals') then return end
    return vcp_set_seal(self, _seal, silent, immediate)
end

--============================================================
-- Legendary Jokers (all but 20)
--============================================================

local vcp_showman = SMODS.showman
function SMODS.showman(card_key, ...)
    if card_key == 'c_soul' and m('vcp_no_legendaries') then return false end
    return vcp_showman(card_key, ...)
end

local vcp_create_card = create_card
function create_card(_type, area, legendary, _rarity, skip_materialize, soulable, forced_key, ...)
    if m('vcp_no_legendaries') then
        G.GAME.used_jokers['c_soul'] = true
        if forced_key == 'c_soul' then forced_key = nil end
    end
    return vcp_create_card(_type, area, legendary, _rarity, skip_materialize, soulable, forced_key, ...)
end

--============================================================
-- Run-shape hooks
--============================================================

local function vcp_run(ch)
    return ch and type(ch.id) == 'string' and ch.id:find('^c_vcp_') ~= nil
end

local function gold_stake()
    for i, s in ipairs(G.P_CENTER_POOLS.Stake or {}) do
        if s.key == 'stake_gold' then return i end
    end
    return 8
end

local vcp_start_run = Game.start_run
function Game:start_run(args)
    args = args or {}
    local fresh = not args.savetext and vcp_run(args.challenge)
    if fresh then args.stake = gold_stake() end
    vcp_start_run(self, args)
    if not (fresh and G.GAME and G.GAME.modifiers) then return end

    if m('vcp_eternal_perishable') then G.GAME.modifiers.cry_eternal_perishable_compat = true end

    if m('vcp_no_legendaries') then
        G.GAME.used_jokers['c_soul'] = true
        for _, v in ipairs(G.P_JOKER_RARITY_POOLS[4]) do G.GAME.banned_keys[v.key] = true end
    end

    if m('vcp_level_two') then
        for name in pairs(G.GAME.hands or {}) do level_up_hand(nil, name, true, 1) end
    end

    if m('vcp_dead_quarter') and G.playing_cards then
        local cards = {}
        for _, c in ipairs(G.playing_cards) do cards[#cards + 1] = c end
        pseudoshuffle(cards, pseudoseed('vcp_dead_quarter'))
        for i = 1, math.floor(#cards / 4) do
            cards[i].ability.perma_debuff = true
            cards[i]:set_debuff(true)
        end
    end
end

--============================================================
-- Challenge list
--============================================================

local VANILLA_OF = {}
local GOLD_DISCARDS = 2

local function beaten(id)
    local p = G.PROFILES and G.PROFILES[G.SETTINGS.profile]
    return (p and p.challenge_progress and p.challenge_progress.completed[id]) and true or false
end

local function relabel(node, from, to)
    if type(node) ~= 'table' then return false end
    if node.config and node.config.text == from then node.config.text = to; return true end
    for _, child in ipairs(node.nodes or {}) do
        if relabel(child, from, to) then return true end
    end
    return false
end

local vcp_list_page = G.UIDEF.challenge_list_page
function G.UIDEF.challenge_list_page(_page)
    local root = vcp_list_page(_page)
    local first = G.CHALLENGE_PAGE_SIZE * (_page or 0)
    for i, row in ipairs(root.nodes or {}) do
        local ch = G.CHALLENGES[first + i]
        if ch and VANILLA_OF[ch.id] and not SMODS.challenge_is_unlocked(ch, first + i) then
            relabel(row, localize('k_locked'), localize(ch.id, 'challenge_names'))
        end
    end
    return root
end

local vcp_description_tab = G.UIDEF.challenge_description_tab
function G.UIDEF.challenge_description_tab(args)
    local ch = args and args._tab == 'Rules' and G.CHALLENGES[args._id]
    if not (ch and VANILLA_OF[ch.id]) then return vcp_description_tab(args) end
    local vanilla_params = get_starting_params
    get_starting_params = function()
        local params = vanilla_params()
        params.discards = GOLD_DISCARDS
        return params
    end
    local ok, tab = pcall(vcp_description_tab, args)
    get_starting_params = vanilla_params
    if not ok then error(tab, 0) end
    return tab
end

--============================================================
-- Ban list helpers
--============================================================

local function pool_ids(pool_key, filter)
    return function()
        local out = {}
        for _, v in ipairs(G.P_CENTER_POOLS[pool_key] or {}) do
            if v.key and (not filter or filter(v)) then out[#out + 1] = { id = v.key } end
        end
        table.sort(out, function(a, b) return a.id < b.id end)
        return out
    end
end

local function merge_pools(...)
    local parts = { ... }
    return function()
        local out, seen = {}, {}
        for _, part in ipairs(parts) do
            for _, e in ipairs(type(part) == 'function' and part() or part) do
                if not seen[e.id] then seen[e.id] = true; out[#out + 1] = e end
            end
        end
        return out
    end
end

local ban_planets = pool_ids('Planet')
local ban_planet_packs = pool_ids('Booster', function(v)
    return v.kind == 'Celestial' or (v.key or ''):find('celestial')
end)

local ban_buffoon_packs = { id = 'p_buffoon_normal_1', ids = {
    'p_buffoon_normal_1', 'p_buffoon_normal_2', 'p_buffoon_jumbo_1', 'p_buffoon_mega_1',
} }

local ban_joker_tags = {
    { id = 'tag_rare' }, { id = 'tag_uncommon' }, { id = 'tag_holo' }, { id = 'tag_polychrome' },
    { id = 'tag_negative' }, { id = 'tag_foil' }, { id = 'tag_buffoon' }, { id = 'tag_top_up' },
}

local ban_extra_hands = { { id = 'v_grabber' }, { id = 'v_nacho_tong' }, { id = 'j_burglar' } }

--============================================================
-- Deck builder
--============================================================

local function build_deck(each)
    local t = {}
    for _, s in ipairs(SUITS) do
        for _, r in ipairs(RANKS) do
            local n, e, g = each(r)
            for _ = 1, n or 0 do t[#t + 1] = { s = s, r = r, e = e, g = g } end
        end
    end
    return { type = 'Challenge Deck', cards = t }
end

local function set_of(...)
    local t = {}
    for _, k in ipairs({ ... }) do t[k] = true end
    return t
end

local FACE = set_of('J', 'Q', 'K')

--============================================================
-- Challenges
--============================================================

local GOLD = { id = 'vcp_gold_stake' }
local NO_LEGENDARIES = { id = 'vcp_no_legendaries' }

local function challenge(key, name, vanilla_id, opts)
    opts = opts or {}
    local custom = { GOLD }
    if not opts.jokerless then custom[2] = NO_LEGENDARIES end
    for _, rule in ipairs(opts.custom or {}) do custom[#custom + 1] = rule end
    local modifiers, sets_discards = opts.modifiers or {}, false
    for _, mod in ipairs(modifiers) do sets_discards = sets_discards or mod.id == 'discards' end
    if not sets_discards then modifiers[#modifiers + 1] = { id = 'discards', value = GOLD_DISCARDS, no_ui = true } end
    VANILLA_OF['c_vcp_' .. key] = vanilla_id
    SMODS.Challenge{
        key = key,
        loc_txt = { name = name },
        button_colour = HEX('C7972B'),
        unlocked = function() return beaten(vanilla_id) end,
        rules = { custom = custom, modifiers = modifiers },
        jokers = opts.jokers or {},
        consumeables = opts.consumeables or {},
        vouchers = opts.vouchers or {},
        deck = opts.deck or { type = 'Challenge Deck' },
        restrictions = {
            banned_cards = opts.banned_cards or {},
            banned_tags  = opts.banned_tags or {},
            banned_other = opts.banned_other or {},
        },
    }
end

challenge('omelette_plus', 'The Omelette+', 'c_omelette_1', {
    custom = { { id = 'no_reward' }, { id = 'no_extra_hand_money' }, { id = 'no_interest' } },
    jokers = { { id = 'j_egg' }, { id = 'j_egg' }, { id = 'j_egg' }, { id = 'j_egg' } },
    banned_cards = {
        { id = 'v_seed_money' }, { id = 'v_money_tree' }, { id = 'j_to_the_moon' },
        { id = 'j_rocket' }, { id = 'j_golden' }, { id = 'j_satellite' },
    },
})

local CITY_NUMBERS = set_of('7', '8', '9', 'T')
challenge('city_plus', '15 Minute City+', 'c_city_1', {
    custom = { { id = 'vcp_city_deck' } },
    jokers = { { id = 'j_ride_the_bus', eternal = true }, { id = 'j_shortcut', eternal = true } },
    deck = build_deck(function(r) return FACE[r] and 3 or CITY_NUMBERS[r] and 1 or 0 end),
})

challenge('rich_plus', 'Rich get Richer+', 'c_rich_1', {
    custom = { { id = 'chips_dollar_cap' }, { id = 'vcp_hand_cost', value = 5 } },
    modifiers = { { id = 'dollars', value = 100 } },
    vouchers = { { id = 'v_seed_money' }, { id = 'v_money_tree' } },
})

challenge('knife_plus', "On a Knife's Edge+", 'c_knife_1', {
    custom = { { id = 'vcp_follow_through' } },
    jokers = { { id = 'j_ceremonial', eternal = true, pinned = true } },
})

challenge('xray_plus', 'X-ray Vision+', 'c_xray_1', {
    custom = { { id = 'flipped_cards', value = 3 } },
})

local MAD_RANKS = set_of('2', '3', '4', '5', '6', '7', '8', '9')
challenge('mad_world_plus', 'Mad World+', 'c_mad_world_1', {
    custom = { { id = 'no_reward' }, { id = 'no_extra_hand_money' }, { id = 'no_interest' } },
    jokers = {
        { id = 'j_pareidolia', edition = 'negative', eternal = true },
        { id = 'j_business', eternal = true },
    },
    deck = build_deck(function(r) return MAD_RANKS[r] and 1 or 0 end),
    banned_other = { { id = 'bl_plant', type = 'blind' } },
})

challenge('luxury_plus', 'Luxury Tax+', 'c_luxury_1', {
    custom = { { id = 'minus_hand_size_per_X_dollar', value = 4 } },
    modifiers = { { id = 'hand_size', value = 10 } },
    banned_cards = { { id = 'j_vagabond' }, { id = 'j_credit_card' } },
})

challenge('non_perishable_plus', 'Non-Perishable+', 'c_non_perishable_1', {
    custom = { { id = 'all_eternal' }, { id = 'vcp_eternal_perishable' } },
    banned_cards = {
        { id = 'j_gros_michel' }, { id = 'j_ice_cream' }, { id = 'j_cavendish' },
        { id = 'j_turtle_bean' }, { id = 'j_ramen' }, { id = 'j_diet_cola' },
        { id = 'j_selzer' }, { id = 'j_popcorn' }, { id = 'j_mr_bones' },
        { id = 'j_invisible' }, { id = 'j_luchador' },
    },
    banned_other = { { id = 'bl_final_leaf', type = 'blind' } },
})

local MEDUSA_STONE = set_of('T', 'J', 'Q', 'K', 'A')
challenge('medusa_plus', 'Medusa+', 'c_medusa_1', {
    custom = { { id = 'vcp_medusa_deck' } },
    jokers = {
        { id = 'j_marble', eternal = true },
        { id = 'j_marble', eternal = true, edition = 'negative' },
        { id = 'j_marble', eternal = true, edition = 'negative' },
    },
    deck = build_deck(function(r) return 1, MEDUSA_STONE[r] and 'm_stone' or nil end),
    banned_cards = { { id = 'j_stone' }, { id = 'j_blue_joker' }, { id = 'j_hologram' } },
})

challenge('double_nothing_plus', 'Double or Nothing+', 'c_double_nothing_1', {
    custom = { { id = 'debuff_played_cards' }, { id = 'vcp_dead_quarter' } },
    deck = build_deck(function() return 1, nil, 'Red' end),
})

challenge('typecast_plus', 'Typecast+', 'c_typecast_1', {
    custom = { { id = 'set_eternal_ante', value = 3 }, { id = 'set_joker_slots_ante', value = 3 } },
    banned_other = { { id = 'bl_final_leaf', type = 'blind' } },
})

challenge('inflation_plus', 'Inflation+', 'c_inflation_1', {
    custom = { { id = 'inflation' }, { id = 'vcp_hyperinflation' } },
    jokers = { { id = 'j_credit_card' } },
    banned_cards = { { id = 'v_clearance_sale' }, { id = 'v_liquidation' } },
})

challenge('bram_poker_plus', 'Bram Poker+', 'c_bram_poker_1', {
    custom = { { id = 'no_shop_jokers' }, { id = 'vcp_lone_vampire' } },
    jokers = { { id = 'j_vampire', eternal = true } },
    consumeables = { { id = 'c_empress' }, { id = 'c_emperor' } },
    vouchers = {
        { id = 'v_magic_trick' }, { id = 'v_illusion' },
        { id = 'v_overstock_norm' }, { id = 'v_overstock_plus' },
    },
    banned_cards = { ban_buffoon_packs },
    banned_tags = ban_joker_tags,
})

local FRAGILE_CUT = set_of('A', 'K', 'Q')
challenge('fragile_plus', 'Fragile+', 'c_fragile_1', {
    custom = { { id = 'vcp_fragile_deck' } },
    jokers = {
        { id = 'j_oops', eternal = true, edition = 'negative' },
        { id = 'j_oops', eternal = true, edition = 'negative' },
    },
    deck = build_deck(function(r) return FRAGILE_CUT[r] and 0 or 1, 'm_glass' end),
    banned_cards = {
        { id = 'c_magician' }, { id = 'c_empress' }, { id = 'c_heirophant' }, { id = 'c_chariot' },
        { id = 'c_devil' }, { id = 'c_tower' }, { id = 'c_lovers' }, { id = 'c_incantation' },
        { id = 'c_grim' }, { id = 'c_familiar' }, { id = 'c_cryptid' },
        { id = 'p_standard_normal_1', ids = {
            'p_standard_normal_1', 'p_standard_normal_2', 'p_standard_normal_3', 'p_standard_normal_4',
            'p_standard_jumbo_1', 'p_standard_jumbo_2', 'p_standard_mega_1', 'p_standard_mega_2',
        } },
        { id = 'j_marble' }, { id = 'j_vampire' }, { id = 'j_midas_mask' }, { id = 'j_certificate' },
        { id = 'v_magic_trick' }, { id = 'v_illusion' },
    },
    banned_tags = { { id = 'tag_standard' } },
})

challenge('monolith_plus', 'Monolith+', 'c_monolith_1', {
    custom = { { id = 'vcp_no_planets' }, { id = 'vcp_level_two' } },
    jokers = {
        { id = 'j_obelisk', eternal = true },
        { id = 'j_marble', eternal = true, edition = 'negative' },
    },
    banned_cards = merge_pools(ban_planets, ban_planet_packs, {
        { id = 'c_high_priestess' },
        { id = 'v_planet_merchant' }, { id = 'v_planet_tycoon' },
        { id = 'v_telescope' }, { id = 'v_observatory' },
    }),
    banned_tags = { { id = 'tag_meteor' } },
})

challenge('blast_off_plus', 'Blast Off+', 'c_blast_off_1', {
    modifiers = {
        { id = 'hands', value = 2 }, { id = 'discards', value = 2 }, { id = 'joker_slots', value = 4 },
    },
    jokers = { { id = 'j_constellation', eternal = true }, { id = 'j_rocket', eternal = true } },
    vouchers = { { id = 'v_planet_merchant' }, { id = 'v_planet_tycoon' } },
    banned_cards = {
        { id = 'v_grabber' }, { id = 'v_nacho_tong' }, { id = 'v_wasteful' }, { id = 'v_recyclomancy' },
        { id = 'j_burglar' }, { id = 'j_merry_andy' }, { id = 'j_drunkard' },
    },
})

challenge('five_card_plus', 'Five-Card Draw+', 'c_five_card_1', {
    custom = { { id = 'vcp_five_cards' } },
    modifiers = {
        { id = 'hand_size', value = 5 }, { id = 'joker_slots', value = 7 }, { id = 'discards', value = 6 },
    },
    jokers = { { id = 'j_card_sharp', eternal = true }, { id = 'j_joker', eternal = true } },
    banned_cards = {
        { id = 'j_juggler' }, { id = 'j_troubadour' }, { id = 'j_turtle_bean' },
        { id = 'v_paint_brush' }, { id = 'v_palette' },
    },
})

challenge('golden_needle_plus', 'Golden Needle+', 'c_golden_needle_1', {
    custom = { { id = 'discard_cost', value = 1 } },
    modifiers = {
        { id = 'hands', value = 1 }, { id = 'discards', value = 5 }, { id = 'dollars', value = 10 },
    },
    jokers = { { id = 'j_credit_card' } },
    banned_cards = ban_extra_hands,
})

challenge('cruelty_plus', 'Cruelty+', 'c_cruelty_1', {
    custom = {
        { id = 'no_reward_specific', value = 'Small' }, { id = 'no_reward_specific', value = 'Big' },
        { id = 'no_interest' }, { id = 'no_extra_hand_money' },
    },
    modifiers = { { id = 'joker_slots', value = 3 }, { id = 'dollars', value = 10 } },
})

challenge('jokerless_plus', 'Jokerless+', 'c_jokerless_1', {
    jokerless = true,
    custom = { { id = 'no_shop_jokers' }, { id = 'vcp_no_seals' } },
    modifiers = { { id = 'joker_slots', value = 0 } },
    banned_cards = {
        { id = 'c_judgement' }, { id = 'c_wraith' }, { id = 'c_soul' }, { id = 'v_antimatter' },
        ban_buffoon_packs,
        { id = 'c_talisman' }, { id = 'c_deja_vu' }, { id = 'c_trance' }, { id = 'c_medium' },
        { id = 'c_wheel_of_fortune' }, { id = 'c_temperance' }, { id = 'v_blank' },
    },
    banned_tags = ban_joker_tags,
    banned_other = {
        { id = 'bl_final_acorn', type = 'blind' }, { id = 'bl_final_heart', type = 'blind' },
        { id = 'bl_final_leaf', type = 'blind' },
    },
})
