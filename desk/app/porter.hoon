::  porter: lets the ships on a list talk to a language model through tlon, in
::  dms and, when they mention us, in group channels.
::
::  the model runs elsewhere, behind a firewall. a worker beside it asks us for
::  something to do and we hold that request open until there is something, so
::  nothing ever has to reach the model from outside.
::
::  the owner, logged in:
::    GET    /apps/porter                    the page
::    GET    /apps/porter/api/state
::    POST   /apps/porter/api/allow/<ship>   DELETE to take them off
::    POST   /apps/porter/api/open/<on|off>
::    POST   /apps/porter/api/conf           <- {prompt, max, keep}
::    POST   /apps/porter/api/key            -> a new key, shown this once
::    DELETE /apps/porter/api/key
::    POST   /apps/porter/api/forget         <- {in}, a ship or channel to forget
::    POST   /apps/porter/api/rooms/<on|off> answer mentions in channels
::    DELETE /apps/porter/api/job/<id>
::    POST   /apps/porter/api/tool/<off|dm|all>    <- {name}, where it may be used
::    POST   /apps/porter/api/skill/<name>         <- {when, text, reach}, or DELETE
::
::  the worker, with "authorization: Bearer <key>":
::    POST   /porter/poll       <- {model, tools: [{name, about}]}
::                              -> a job, or 204 after a while
::    POST   /porter/step/<id>  <- {use}, what it's using now. 410 if the job is gone
::    POST   /porter/done/<id>  <- {text, story, tokens, model} or {error}
::
::  tools run beside the model; we only say which of them a job may use. skills
::  are instructions, kept here, that the model reads when one fits the job.
::
::  tlon's messages are read and written as json, converted by the marks of
::  the tlon that's installed, so none of its types are copied here.
::
/+  default-agent, dbug, server, fresh
|%
+$  versioned-state  $%(state-0 state-1 state-2)
+$  turn-of  [who=?(%user %assistant) text=@t]
+$  job
  $:  id=@ud
      =ship
      in=@t                     ::  the channel, 'chat/~host/name', or '' for a dm
      text=@t
      msg=@t                    ::  tlon's id for the message
      top=(unit @t)             ::  the message whose thread it's in
      came=@da
      taken=(unit @da)
      tries=@ud
      used=(list @t)            ::  tools and skills so far, newest first
  ==
+$  entry  [=ship in=@t came=@da took=@dr tokens=@ud bad=@t used=(list @t)]
+$  reach  ?(%off %dm %all)     ::  nowhere, in dms, or in channels as well
+$  skill  [when=@t text=@t =reach]
+$  conf   [prompt=@t max=@ud keep=@ud]
+$  state-2
  $:  %2
      allow=(set ship)
      open=_&
      rooms=_&                             ::  answer mentions in channels too
      key=(unit @uvI)           ::  hash of the worker's key
      =conf
      chats=(map @t (list turn-of))        ::  by ship or channel, newest first
      jobs=(list job)                      ::  oldest first
      log=(list entry)                     ::  newest first, never what was said
      knocks=(map ship [n=@ud last=@da])   ::  ships that aren't on the list
      heard=(list @t)                      ::  messages already dealt with
      seen=@da                             ::  the worker's last sign of life
      model=@t
      held=(unit @ta)                      ::  the worker's open request
      next=_1
      last=@da                             ::  when we last sent, for unique ids
      kits=(list [name=@t about=@t])       ::  what the worker says it has
      tools=(map @t reach)                 ::  off unless it's in here
      skills=(map @t skill)
  ==
::  before tools
::
+$  job-1    [id=@ud =ship in=@t text=@t msg=@t top=(unit @t) came=@da taken=(unit @da) tries=@ud]
+$  entry-1  [=ship in=@t came=@da took=@dr tokens=@ud bad=@t]
+$  state-1
  $:  %1
      allow=(set ship)
      open=_&
      rooms=_&                             ::  answer mentions in channels too
      key=(unit @uvI)           ::  hash of the worker's key
      =conf
      chats=(map @t (list turn-of))        ::  by ship or channel, newest first
      jobs=(list job-1)                     ::  oldest first
      log=(list entry-1)                    ::  newest first, never what was said
      knocks=(map ship [n=@ud last=@da])   ::  ships that aren't on the list
      heard=(list @t)                      ::  messages already dealt with
      seen=@da                             ::  the worker's last sign of life
      model=@t
      held=(unit @ta)                      ::  the worker's open request
      next=_1
      last=@da                             ::  when we last sent, for unique ids
  ==
::  before channels
::
+$  job-0    [id=@ud =ship text=@t msg=@t top=(unit @t) came=@da taken=(unit @da) tries=@ud]
+$  entry-0  [=ship came=@da took=@dr tokens=@ud bad=@t]
+$  state-0
  $:  %0
      allow=(set ship)
      open=_&
      key=(unit @uvI)           ::  hash of the worker's key
      =conf
      chats=(map ship (list turn-of))      ::  newest first
      jobs=(list job-0)                     ::  oldest first
      log=(list entry-0)                    ::  newest first, never what was said
      knocks=(map ship [n=@ud last=@da])   ::  ships that aren't on the list
      heard=(list @t)                      ::  messages already dealt with
      seen=@da                             ::  the worker's last sign of life
      model=@t
      held=(unit @ta)                      ::  the worker's open request
      next=_1
      last=@da                             ::  when we last sent, for unique ids
  ==
+$  card  card:agent:gall
++  hold-for   ~s45
++  max-text   8.000
++  max-wait   5
++  max-tries  3
++  first-conf
  ^-  conf
  :+  'You are a helpful assistant in a chat app. Answer plainly and keep it short unless asked for more.'
    600
  12
--
%-  agent:dbug
=|  state-2
=*  state  -
^-  agent:gall
=<
|_  =bowl:gall
+*  this  .
    def   ~(. (default-agent this %|) bowl)
    cor   ~(. +> [bowl ~])
++  on-init
  ^-  (quip card _this)
  ::  a moon starts out open to its parent, anything else to nobody
  ::
  =.  conf  first-conf
  =?  allow  ?=(%earl (clan:title our.bowl))
    (~(put in allow) (sein:title our.bowl now.bowl our.bowl))
  =^  cards  state  abet:listen:cor
  :_  this
  :*  [%pass /eyre/connect %arvo %e %connect [~ /apps/porter] dap.bowl]
      [%pass /eyre/connect/worker %arvo %e %connect [~ /porter] dap.bowl]
      cards
  ==
++  on-save  !>(state)
++  on-load
  |=  old=vase
  ^-  (quip card _this)
  =/  was  !<(versioned-state old)
  =?  was  ?=(%0 -.was)
    :*  %1  allow.was  open.was  &  key.was  conf.was
        (~(gas by *(map @t (list turn-of))) (turn ~(tap by chats.was) |=([=ship l=(list turn-of)] [(scot %p ship) l])))
        (turn jobs.was |=(j=job-0 `job-1`[id.j ship.j '' text.j msg.j top.j came.j taken.j tries.j]))
        (turn log.was |=(e=entry-0 `entry-1`[ship.e '' came.e took.e tokens.e bad.e]))
        knocks.was  heard.was  seen.was  model.was  held.was  next.was  last.was
    ==
  =?  was  ?=(%1 -.was)
    :*  %2  allow.was  open.was  rooms.was  key.was  conf.was  chats.was
        (turn jobs.was |=(j=job-1 `job`[id.j ship.j in.j text.j msg.j top.j came.j taken.j tries.j ~]))
        (turn log.was |=(e=entry-1 `entry`[ship.e in.e came.e took.e tokens.e bad.e ~]))
        knocks.was  heard.was  seen.was  model.was  held.was  next.was  last.was
        ~  ~  ~
    ==
  ?>  ?=(%2 -.was)
  =.  state  was
  =^  cards  state  abet:listen:cor
  [cards this]
++  on-poke
  |=  [=mark =vase]
  ^-  (quip card _this)
  ?.  ?=(%handle-http-request mark)  (on-poke:def mark vase)
  =+  !<([eyre-id=@ta req=inbound-request:eyre] vase)
  ::  only our own eyre may say that a request is logged in
  ::
  ?>  |(!authenticated.req =(src our):bowl)
  =^  cards  state  abet:(serve:cor eyre-id req)
  [cards this]
++  on-watch
  |=  =path
  ?:  ?=([%http-response @ ~] path)  `this
  (on-watch:def path)
++  on-leave
  |=  =path
  ?.  ?=([%http-response @ ~] path)  `this
  `this(held ?:(=(held `i.t.path) ~ held))
++  on-agent
  |=  [=wire =sign:agent:gall]
  ^-  (quip card _this)
  ?+    wire  (on-agent:def wire sign)
      [%tlon ?(~ [%channels ~])]
    ?+    -.sign  `this
        %kick  [[(wait:cor /listen ~s5)]~ this]
        %watch-ack
      ?~  p.sign  `this
      [[(wait:cor /listen ~m1)]~ this]
    ::
        %fact
      =^  cards  state  abet:(hear:cor cage.sign)
      [cards this]
    ==
  ::
      [%send *]
    ?.  ?=([%poke-ack ~ *] sign)  `this
    %-  (slog leaf+"porter: tlon refused {(spud wire)}" (scag 4 u.p.sign))
    `this
  ==
++  on-arvo
  |=  [=wire =sign-arvo]
  ^-  (quip card _this)
  ?+    wire  (on-arvo:def wire sign-arvo)
      [%eyre %connect *]  `this
      [%listen ~]
    =^  cards  state  abet:listen:cor
    [cards this]
  ::
      [%hold @ ~]
    ?.  =(held `i.t.wire)  `this
    :_  this(held ~)
    (give-simple-payload:app:server i.t.wire [[204 ~] ~])
  ==
++  on-peek   on-peek:def
++  on-fail   on-fail:def
--
::
|_  [=bowl:gall dek=(list card)]
+*  cor  .
++  abet  [(flop dek) state]
++  emit  |=(=card cor(dek [card dek]))
++  emil  |=(cards=(list card) cor(dek (weld (flop cards) dek)))
++  wait  |=([=wire for=@dr] `card`[%pass wire %arvo %b %wait (add now.bowl for)])
++  give
  |=  [eyre-id=@ta =simple-payload:http]
  (emil (give-simple-payload:app:server eyre-id simple-payload))
::
::  |tlon
::
++  tlon  `path`/(scot %p our.bowl)/groups/(scot %da now.bowl)
++  tlon-up  |=(dap=term .^(? %gu /(scot %p our.bowl)/[dap]/(scot %da now.bowl)/$))
++  tlon-has  |=(=path .^(? %cu (weld tlon path)))
::  +listen: follow every dm and channel. +watch is only sent when we aren't already
::
++  listen
  ?.  &((tlon-up %chat) (tlon-up %channels))  (emit (wait /listen ~m1))
  =?  cor  !(~(has by wex.bowl) [/tlon our.bowl %chat])
    =/  =path  ?:((tlon-has /mar/writ-response-4/hoon) /v4 /v3)
    (emit %pass /tlon %agent [our.bowl %chat] %watch path)
  ?:  (~(has by wex.bowl) [/tlon/channels our.bowl %channels])  cor
  =/  =path  ?:((tlon-has /mar/channel/response-5/hoon) /v4 /v3)
  (emit %pass /tlon/channels %agent [our.bowl %channels] %watch path)
::
++  hear
  |=  =cage
  ^+  cor
  ?:  ?=(?(%channel-response-4 %channel-response-5) p.cage)  (hear-channel cage)
  ?.  ?=(?(%writ-response-3 %writ-response-4) p.cage)  cor
  =/  =tube:clay  .^(tube:clay %cc (weld tlon `path`/[p.cage]/json))
  =/  =json  !<(json (tube q.cage))
  =/  whom=@t  (str (get json 'whom'))
  =/  who=(unit ship)  (slaw %p whom)
  ::  only direct messages: group chats have other people in them
  ::
  ?~  who  cor
  ?:  =(u.who our.bowl)  cor
  =/  msg=@t  (ident (get json 'id'))
  =/  res  (get json 'response')
  =/  say
    |=  [id=@t top=(unit @t) =^json]
    ^+  cor
    ::  a bot's author is more than a name, and we don't talk to bots
    ::
    ?.  =(whom (ident (get json 'author')))  cor
    (take-message u.who '' id top (story-text (get json 'content')))
  ?^  add=(get res 'add')
    (say msg ~ (get add 'essay'))
  =/  reply  (get res 'reply')
  ?~  reply  cor
  =/  add  (get (get reply 'delta') 'add')
  ?~  add  cor
  (say (ident (get reply 'id')) `msg (get add 'reply-essay'))
::
++  hear-channel
  |=  =cage
  ^+  cor
  ?.  rooms  cor
  =/  =tube:clay  .^(tube:clay %cc (weld tlon `path`/[p.cage]/json))
  =/  =json  !<(json (tube q.cage))
  =/  in=@t  (str (get json 'nest'))
  =/  post  (get (get json 'response') 'post')
  =/  res   (get post 'r-post')
  =/  id=@t  (dotted (ident (get post 'id')))
  ?:  |(=('' in) =('' id))  cor
  =/  say
    |=  [id=@t top=(unit @t) =^json]
    ^+  cor
    ::  a bot's author has no plain name, so this skips bots
    ::
    =/  who=(unit ship)  (slaw %p (ident (get json 'author')))
    ?~  who  cor
    ?:  =(u.who our.bowl)  cor
    ::  joining a channel, or catching up with one, brings its past along
    ::
    =/  sent=@da  (from-unix-ms:chrono:userlib (num (get json 'sent')))
    ?:  (lth sent (sub now.bowl ~m15))  cor
    =/  text  (mention (story-text (get json 'content')))
    ?~  text  cor
    (take-message u.who in id top u.text)
  ?^  set=(get res 'set')
    (say id ~ (get set 'essay'))
  =/  reply  (get res 'reply')
  =/  set    (get (get reply 'r-reply') 'set')
  =/  rid    (dotted (ident (get reply 'id')))
  ?:  |(?=(~ set) =('' rid))  cor
  =/  memo  (get set 'reply-essay')
  (say rid `id ?~(memo (get set 'memo') memo))
::  +mention: what was said to us, if we were named
::
++  mention
  |=  text=@t
  ^-  (unit @t)
  =/  us   (trip (scot %p our.bowl))
  =/  tap  (trip (trim-text text))
  ?~  (find us tap)  ~
  ?.  =(us (scag (lent us) tap))  `(crip tap)
  `(trim-text (crip (slag (lent us) tap)))
::
++  take-message
  |=  [who=ship in=@t id=@t top=(unit @t) text=@t]
  ^+  cor
  =/  mark  (cat 3 in id)
  ?:  (lien heard |=(h=@t =(h mark)))  cor
  =.  heard  (scag 200 `(list @t)`[mark heard])
  ?.  (~(has ^in allow) who)
    =/  had  `[n=@ud last=@da]`(~(gut by knocks) who [0 now.bowl])
    ?:  &(=(0 n.had) (gte ~(wyt by knocks) 50))  cor
    cor(knocks (~(put by knocks) who [+(n.had) now.bowl]))
  =?  cor  =('' in)  (accept who)
  ?.  open
    (send who in (spot in id top) (plain 'I\'m switched off right now, so I won\'t see this. Try again later.'))
  =.  text  (trim-text text)
  ?:  =('' text)
    ?:  =('' in)  cor
    (send who in (spot in id top) (plain 'Yes?'))
  ?:  =('/new' text)
    =.  chats  (~(del by chats) (place who in))
    (send who in (spot in id top) (plain 'Starting over.'))
  =/  waiting  (lent (skim jobs |=(j=job =(ship.j who))))
  ?:  (gte waiting max-wait)
    (send who in (spot in id top) (plain 'I still have five of your messages to answer. Try again after those.'))
  =/  =job  [next who in text id top now.bowl ~ 0 ~]
  =.  next  +(next)
  =.  jobs  (snoc jobs job)
  =?  cor  &(=(0 waiting) !online)
    (send who in (spot in id top) (plain 'The model is offline right now. I\'ll answer when it\'s back.'))
  hand
::  +place: whose memory it is. every channel has its own, so that nothing said
::  in a dm can come up in front of others
::
++  place  |=([who=ship in=@t] ?:(=('' in) (scot %p who) in))
::  +spot: the thread to answer in. notebooks and galleries get comments
::
++  spot
  |=  [in=@t id=@t top=(unit @t)]
  ^-  (unit @t)
  ?^  top  top
  ?:  |(=('' in) =('chat/' (end [3 5] in)))  ~
  `id
::  +accept: a first message is an invitation until it's answered
::
++  accept
  |=  who=ship
  ^+  cor
  =/  asked  .^((set ship) %gx /(scot %p our.bowl)/chat/(scot %da now.bowl)/dm/invited/ships)
  ?.  (~(has in asked) who)  cor
  (poke-tlon %chat %chat-dm-rsvp (pairs:enjs:format ~[ship+(ship-json who) ok+b+&]))
::
++  poke-tlon
  |=  [dap=term =mark =json]
  ^+  cor
  =/  =tube:clay  .^(tube:clay %cc (weld tlon `path`/json/[mark]))
  (emit %pass /send/[mark] %agent [our.bowl dap] %poke mark (tube !>(json)))
::
::  +act: do something to a message, or to a reply in its thread
::
++  act
  |=  [who=ship in=@t top=(unit @t) id=@t kind=@t =json]
  ^+  cor
  =,  enjs:format
  ?.  =('' in)
    =/  mark  ?:((tlon-has /mar/channel/action-2/hoon) %channel-action-2 %channel-action-1)
    =/  what
      ?~  top  (frond kind json)
      (frond 'reply' (pairs ~[id+s+u.top action+(frond kind json)]))
    %^  poke-tlon  %channels  mark
    (frond 'channel' (pairs ~[nest+s+in action+(frond 'post' what)]))
  =/  mark  ?:((tlon-has /mar/chat/dm/action-2/hoon) %chat-dm-action-2 %chat-dm-action-1)
  =/  delta  (frond kind json)
  %^  poke-tlon  %chat  mark
  %-  pairs
  :~  ship+(ship-json who)
      :-  'diff'
      ?~  top  (pairs ~[id+s+id delta+delta])
      %-  pairs
      :~  id+s+u.top
          :-  'delta'
          (frond 'reply' (pairs ~[id+s+id meta+~ delta+delta]))
  ==  ==
::
++  send
  |=  [who=ship in=@t top=(unit @t) story=json]
  ^+  cor
  =,  enjs:format
  ::  tlon counts in milliseconds, and an id must never repeat
  ::
  =/  ms=@ud  (max (unm:chrono:userlib now.bowl) +((unm:chrono:userlib last)))
  =/  sent=@da  (from-unix-ms:chrono:userlib ms)
  =.  last  sent
  =/  id=@t  (rap 3 (scot %p our.bowl) '/' (scot %ud sent) ~)
  =/  room   !=('' in)
  =/  memo=(list [@t json])
    :~  content+?.(&(room ?=(~ top)) story (address who story))
        author+(ship-json our.bowl)
        sent+(numb ms)
        blob+~
    ==
  =/  essay=json  (pairs (weld memo `(list [@t json])`~[kind+s+'/chat' meta+~]))
  =/  add=json
    ?:  room  ?^(top (pairs memo) essay)
    ?^  top  (pairs ~[reply-essay+(pairs memo) time+~])
    (pairs ~[essay+essay time+~])
  (act who in top id 'add' add)
::  +address: out in a channel, say who it's for
::
++  address
  |=  [who=ship story=json]
  ^-  json
  ?.  ?=([%a *] story)  story
  =/  to=(list json)  ~[(frond:enjs:format 'ship' (ship-json who)) s+' ']
  =/  first  ?~(p.story ~ (get i.p.story 'inline'))
  ?.  &(?=(^ p.story) ?=([%a *] first))
    [%a (frond:enjs:format 'inline' a+to) p.story]
  [%a (frond:enjs:format 'inline' a+(weld to p.first)) t.p.story]
::  +eyes: a mark on the message being answered, gone when it has been
::
++  eyes
  |=  [=job on=?]
  ^+  cor
  =,  enjs:format
  =/  me  (ship-json our.bowl)
  ?:  =('' in.job)
    ?.  on  (act ship.job '' top.job msg.job 'del-react' me)
    (act ship.job '' top.job msg.job 'add-react' (pairs ~[author+me react+s+'👀']))
  =/  who=(list [@t json])  ~[id+s+msg.job ship+me]
  ?.  on  (act ship.job in.job top.job msg.job 'del-react' (pairs who))
  (act ship.job in.job top.job msg.job 'add-react' (pairs [react+s+'👀' who]))
::
::  |work
::
++  online
  ?|  ?=(^ held)
      (lth (sub now.bowl (min now.bowl seen)) ~s75)
      (lien jobs |=(j=job &(?=(^ taken.j) (lth (sub now.bowl u.taken.j) ~m15))))
  ==
::  +hand: give the oldest job to the worker, if it's there to take one
::
++  hand
  ^+  cor
  ::  copies, because looking inside the state itself would narrow its type
  ::
  =/  line  held
  =/  todo  jobs
  ?:  |(?=(~ line) ?=(~ todo) !open)  cor
  =/  =job  i.todo
  =/  eyre-id=@ta  u.line
  =.  jobs  [job(taken `now.bowl, tries +(tries.job)) t.todo]
  =.  held  ~
  =.  cor  ?.(=(0 tries.job) cor (eyes job &))
  (give eyre-id (json-response:gen:server (job-json job)))
::
++  job-json
  |=  =job
  ^-  json
  =,  enjs:format
  =/  line
    |=  [who=@t text=@t]
    (pairs ~[role+s+who content+s+text])
  =/  said  (flop (scag keep.conf (~(gut by chats) (place ship.job in.job) ~)))
  =/  may  |=(=reach ?:(=('' in.job) !?=(%off reach) ?=(%all reach)))
  %-  pairs
  :~  id+(numb id.job)
      max+(numb max.conf)
      tools+a+(murn ~(tap by tools) |=([name=@t =reach] ?.((may reach) ~ `s+name)))
      :-  'skills'
      :-  %a
      %+  murn  ~(tap by skills)
      |=  [name=@t =skill]
      ?.  (may reach.skill)  ~
      `(pairs ~[name+s+name when+s+when.skill text+s+text.skill])
      :-  'messages'
      :-  %a
      %+  weld
        :_  (turn said |=(t=turn-of (line who.t text.t)))
        %+  line  'system'
        %+  rap  3
        :~  prompt.conf  '\0a\0aYou are '  (scot %p our.bowl)
            ' on Urbit, talking with '  (scot %p ship.job)
            ?:(=('' in.job) '.' ' in a group channel that others can read. You only see the messages that mention you.')
        ==
      ~[(line 'user' text.job)]
  ==
::  +poll: the worker is free. a job it still has out is one it dropped
::
++  poll
  |=  [eyre-id=@ta =json]
  ^+  cor
  =.  model  (end [3 120] (str (get json 'model')))
  =.  kits
    %+  murn  (scag 40 (arr (get json 'tools')))
    |=  =^json
    =/  name  (end [3 40] (str (get json 'name')))
    ?:  =('' name)  ~
    `[name (end [3 200] (str (get json 'about')))]
  =.  seen  now.bowl
  ::  an error while handling a message ends that subscription for good
  ::
  =?  cor  &((tlon-up %chat) (tlon-up %channels))  listen
  =/  line  held
  =?  cor  ?=(^ line)  (give u.line [[204 ~] ~])
  =/  lost  (skim jobs |=(j=job &(?=(^ taken.j) (gte tries.j max-tries))))
  =.  cor
    |-  ^+  cor
    ?~  lost  cor
    =.  cor  (fail i.lost 'the worker stopped part way')
    $(lost t.lost)
  =.  jobs  (turn jobs |=(j=job j(taken ~, used ~)))
  =.  held  `eyre-id
  =.  cor  (emit (wait /hold/[eyre-id] hold-for))
  hand
::  +step: the worker started using something. false if the job is gone
::
++  step
  |=  [id=@ud =json]
  ^-  [? _cor]
  =.  seen  now.bowl
  ?.  (lien jobs |=(j=job =(id.j id)))  [| cor]
  =/  what  (end [3 40] (str (get json 'use')))
  :-  &
  %=    cor
      jobs
    %+  turn  jobs
    |=  j=job
    ?.  =(id.j id)  j
    j(used (scag 20 `(list @t)`[what (skip used.j |=(u=@t =(u what)))]))
  ==
::
++  note
  |=  [=job tokens=@ud bad=@t]
  =/  took  ?~(taken.job ~s0 (sub now.bowl u.taken.job))
  cor(log (scag 100 `(list entry)`[[ship.job in.job came.job took tokens bad used.job] log]))
::
++  drop-job
  |=  id=@ud
  cor(jobs (skip jobs |=(j=job =(id.j id))))
::
++  fail
  |=  [=job why=@t]
  ^+  cor
  =.  cor  (note job 0 (end [3 200] why))
  =.  cor  (eyes job |)
  =.  cor  (drop-job id.job)
  (send ship.job in.job (spot in.job msg.job top.job) (plain 'Sorry, I couldn\'t answer that one.'))
::
++  done
  |=  [id=@ud =json]
  ^+  cor
  =.  seen  now.bowl
  =/  found  (skim jobs |=(j=job =(id.j id)))
  ?~  found  cor
  =/  =job  i.found
  ::  they may have been taken off the list while it was being answered
  ::
  ?.  (~(has in allow) ship.job)  (drop-job id)
  =/  text=@t  (trim-text (str (get json 'text')))
  ?:  =('' text)
    =/  why  (str (get json 'error'))
    (fail job ?:(=('' why) 'no answer' why))
  =.  cor  (note job (num (get json 'tokens')) '')
  =.  cor  (eyes job |)
  =.  cor  (drop-job id)
  =.  chats
    %+  ~(put by chats)  (place ship.job in.job)
    %+  scag  40
    ^-  (list turn-of)
    :*  [%assistant (end [3 max-text] text)]
        [%user text.job]
        (~(gut by chats) (place ship.job in.job) ~)
    ==
  ::  the worker's formatting if tlon can read it, otherwise plain
  ::
  =/  story  (get json 'story')
  =/  rich   (mule |.((send ship.job in.job (spot in.job msg.job top.job) story)))
  ?:  &(?=([%a ^] story) ?=(%& -.rich))  p.rich
  (send ship.job in.job (spot in.job msg.job top.job) (plain text))
::
::  |web
::
++  code  |=([eyre-id=@ta n=@ud] (give eyre-id [[n ~] ~]))
++  serve
  |=  [eyre-id=@ta req=inbound-request:eyre]
  ^+  cor
  =/  method  method.request.req
  =/  header  |=(h=@t (get-header:http h header-list.request.req))
  =/  site=(list @t)  site:(parse-request-line:server url.request.req)
  =/  body=json
    ?~  body.request.req  ~
    ?:  (gth p.u.body.request.req 262.144)  ~
    (fall (de:json:html q.u.body.request.req) ~)
  ?:  ?=([%porter *] site)
    =/  sent  (fall (header 'authorization') '')
    ?.  =(key `(shax sent))  (code eyre-id 401)
    ?.  ?=(%'POST' method)  (code eyre-id 405)
    ?+  t.site  (code eyre-id 404)
      [%poll ~]    (poll eyre-id body)
      [%done @ ~]  =/  id  (slaw %ud i.t.t.site)
                   ?~  id  (code eyre-id 400)
                   =.  cor  (done u.id body)
                   (code eyre-id 204)
      [%step @ ~]  =/  id  (slaw %ud i.t.t.site)
                   ?~  id  (code eyre-id 400)
                   =^  here  cor  (step u.id body)
                   (code eyre-id ?:(here 204 410))
    ==
  ?.  &(authenticated.req =(src our):bowl)
    (give eyre-id (login-redirect:gen:server request.req))
  ?.  ?=([%apps %porter *] site)  (code eyre-id 404)
  =/  site  t.t.site
  =/  file
    |=  [type=@t =path cache=@t]
    =/  base  /(scot %p our.bowl)/[q.byk.bowl]/(scot %da now.bowl)
    =/  =octs
      ?:  =('font/woff2' type)  .^(octs %cx (weld base path))
      (as-octs:mimes:html .^(@t %cx (weld base path)))
    (give eyre-id (~(send fresh bowl req) [[200 ~[['content-type' type] ['cache-control' cache]]] `octs]))
  ?:  ?=(%'GET' method)
    ?+  site  (code eyre-id 404)
      ~             (file 'text/html' /web/index/html 'no-cache')
      [%app ~]      (file 'text/javascript' /web/app/js 'no-cache')
      [%style ~]    (file 'text/css' /web/style/css 'no-cache')
      [%font ~]     (file 'font/woff2' /web/fonts/jetbrains/woff2 'max-age=604800')
      [%api %state ~]  (give eyre-id (json-response:gen:server state-json))
    ==
  ::  changes need a header that other websites can't send for us
  ::
  ?.  =(`'1' (header 'x-porter'))  (code eyre-id 403)
  =/  put=?  ?=(%'POST' method)
  ?.  |(put ?=(%'DELETE' method))  (code eyre-id 405)
  ?+    site  (code eyre-id 404)
      [%api %allow @ ~]
    =/  who  (slaw %p i.t.t.site)
    ?~  who  (code eyre-id 400)
    ?:  =(u.who our.bowl)  (code eyre-id 400)
    =.  knocks  (~(del by knocks) u.who)
    ?:  put
      =.  allow  (~(put in allow) u.who)
      (code eyre-id 204)
    =.  allow  (~(del in allow) u.who)
    =.  chats  (~(del by chats) (scot %p u.who))
    =.  jobs   (skip jobs |=(j=job =(ship.j u.who)))
    (code eyre-id 204)
  ::
      [%api %open ?(%on %off) ~]
    =.  open  =(%on i.t.t.site)
    =.  cor  hand
    (code eyre-id 204)
  ::
      [%api %rooms ?(%on %off) ~]
    =.  rooms  =(%on i.t.t.site)
    (code eyre-id 204)
  ::
      [%api %conf ~]
    =/  max   (num (get body 'max'))
    =/  keep  (num (get body 'keep'))
    ?.  &((gte max 16) (lte max 8.000) (lte keep 40))  (code eyre-id 400)
    =.  conf  [(end [3 max-text] (str (get body 'prompt'))) max keep]
    (code eyre-id 204)
  ::
      [%api %key ~]
    ?.  put
      =.  key  ~
      (code eyre-id 204)
    =/  new=@t  (rsh [3 2] (scot %uv (~(raw og (shas %porter eny.bowl)) 160)))
    =.  key  `(shax (cat 3 'Bearer ' new))
    (give eyre-id (json-response:gen:server s+new))
  ::
      [%api %forget ~]
    =.  chats  (~(del by chats) (str (get body 'in')))
    (code eyre-id 204)
  ::
      [%api %job @ ~]
    =/  id  (slaw %ud i.t.t.site)
    ?~  id  (code eyre-id 400)
    =.  cor  (drop-job u.id)
    (code eyre-id 204)
  ::
      [%api %tool reach ~]
    =/  name  (str (get body 'name'))
    ?:  |(=('' name) (gth (met 3 name) 40))  (code eyre-id 400)
    =.  tools
      ?:  ?=(%off i.t.t.site)  (~(del by tools) name)
      (~(put by tools) name i.t.t.site)
    (code eyre-id 204)
  ::
      [%api %skill @ ~]
    =/  name=@t  i.t.t.site
    ?.  put
      =.  skills  (~(del by skills) name)
      (code eyre-id 204)
    =/  =reach
      =/  r  (str (get body 'reach'))
      ?:(?=(reach r) r %off)
    =/  text  (str (get body 'text'))
    ::  a cut-off instruction could mean something else, so too long is refused
    ::
    ?:  ?|  !(skill-name name)  =('' text)  (gth (met 3 text) max-text)
            &(!(~(has by skills) name) (gte ~(wyt by skills) 40))
        ==
      (code eyre-id 400)
    =.  skills  (~(put by skills) name [(end [3 300] (str (get body 'when'))) text reach])
    (code eyre-id 204)
  ==
::
++  skill-name
  |=  name=@t
  ?&  (lte (met 3 name) 40)
      !=('new' name)
      ?=(^ (rush name (plus ;~(pose low nud hep))))
  ==
::
++  state-json
  ^-  json
  =,  enjs:format
  =/  when  |=(d=@da (numb (unm:chrono:userlib d)))
  %-  pairs
  :~  our+(ship-json our.bowl)
      open+b+open
      rooms+b+rooms
      :-  'channels'
      :-  %a
      %+  murn  ~(tap by chats)
      |=  [in=@t l=(list turn-of)]
      ?:  =('~' (end 3 in))  ~
      `(pairs ~[in+s+in said+(numb (lent l))])
      tlon+b+&((~(has by wex.bowl) [/tlon our.bowl %chat]) (~(has by wex.bowl) [/tlon/channels our.bowl %channels]))
      online+b+online
      seen+?:(=(*@da seen) ~ (when seen))
      model+s+model
      key+b+?=(^ key)
      conf+(pairs ~[prompt+s+prompt.conf max+(numb max.conf) keep+(numb keep.conf)])
      :-  'allow'
      :-  %a
      %+  turn  (sort ~(tap in allow) lth)
      |=  who=@p
      %-  pairs
      :~  ship+(ship-json who)
          said+(numb (lent (~(gut by chats) (scot %p who) ~)))
      ==
      :-  'knocks'
      :-  %a
      %+  turn  (sort ~(tap by knocks) |=([a=[* n=@ b=@da] b=[* n=@ b=@da]] (gth b.a b.b)))
      |=  [who=@p n=@ud last=@da]
      (pairs ~[ship+(ship-json who) n+(numb n) last+(when last)])
      :-  'jobs'
      :-  %a
      %+  turn  jobs
      |=  =job
      %-  pairs
      :~  id+(numb id.job)
          ship+(ship-json ship.job)
          in+s+in.job
          came+(when came.job)
          taken+?~(taken.job ~ (when u.taken.job))
          used+a+(turn used.job |=(u=@t s+u))
      ==
      :-  'log'
      :-  %a
      %+  turn  log
      |=  =entry
      %-  pairs
      :~  ship+(ship-json ship.entry)
          in+s+in.entry
          came+(when came.entry)
          took+(numb (div took.entry ~s1))
          tokens+(numb tokens.entry)
          bad+s+bad.entry
          used+a+(turn (flop used.entry) |=(u=@t s+u))
      ==
      :-  'tools'
      :-  %a
      %+  turn  kits
      |=  [name=@t about=@t]
      (pairs ~[name+s+name about+s+about reach+s+(~(gut by tools) name %off)])
      :-  'skills'
      :-  %a
      %+  turn  (sort ~(tap by skills) aor)
      |=  [name=@t =skill]
      (pairs ~[name+s+name when+s+when.skill text+s+text.skill reach+s+reach.skill])
  ==
::
::  |json
::
++  ship-json  |=(=ship `json`s+(scot %p ship))
++  get
  |=  [=json key=@t]
  ^-  ^json
  ?.  ?=([%o *] json)  ~
  (~(gut by p.json) key ~)
++  arr  |=(=json ?:(?=([%a *] json) p.json ~))
++  str  |=(=json ?:(?=([%s *] json) p.json ''))
++  num  |=(=json ?.(?=([%n *] json) 0 (fall (rush p.json dem) 0)))
::  tlon writes ids and ships as numbers with quotes inside
::
++  ident
  |=  =json
  ^-  @t
  ?+  json  ''
    [%s *]  p.json
    [%n *]  (crip (skip (trip p.json) |=(c=@ =(c '"'))))
  ==
::  +dotted: channels gives out ids as '1234' but only takes '1.234'
::
++  dotted
  |=  t=@t
  ^-  @t
  ?^  (slaw %ud t)  t
  =/  n  (rush t dem)
  ?~(n '' (scot %ud u.n))
++  trim-text
  |=  t=@t
  ^-  @t
  (crip (flop (skip-gap (flop (skip-gap (trip (end [3 max-text] t)))))))
++  skip-gap
  |=  t=tape
  ^-  tape
  ?~  t  ~
  ?:((lte i.t ' ') $(t t.t) t)
::  +plain: text as a tlon story, line by line
::
++  plain
  |=  text=@t
  ^-  json
  =/  lines  (to-wain:format text)
  :-  %a  :_  ~
  %+  frond:enjs:format  'inline'
  :-  %a
  |-  ^-  (list json)
  ?~  lines  ~
  ?~  t.lines  ~[s+i.lines]
  [s+i.lines (frond:enjs:format 'break' ~) $(lines t.lines)]
::  +story-text: the words of a tlon story
::
++  story-text
  |=  =json
  ^-  @t
  ?+    json  ''
      [%s *]  p.json
      [%n *]  (ident json)
      [%a *]  (rap 3 (turn p.json story-text))
      [%o *]
    =/  parts  ~(tap by p.json)
    ?.  ?=([[@ *] ~] parts)
      ::  a link, a task, a listing or some code: what it says
      ::
      %+  rap  3
      :~  (story-text (get json 'code'))
          (story-text (get json 'content'))
          (story-text (get json 'text'))
      ==
    =/  val  q.i.parts
    ?+  p.i.parts  (story-text val)
      %break       '\0a'
      %inline      (cat 3 (story-text val) '\0a')
      %block       (cat 3 (story-text val) '\0a')
      %blockquote  (rap 3 '> ' (story-text val) '\0a' ~)
      %image       '[picture]'
      %cite        '[quoted post]'
      %item        (cat 3 (story-text val) '\0a')
      %list        (story-text (get val 'items'))
      %rule        ''
    ==
  ==
--
