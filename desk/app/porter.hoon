::  porter: lets the ships on a list talk to a language model through tlon and
::  noltbook (whose messages are also glurff's), in dms and, when they mention
::  us, in group channels and shared notes.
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
::    POST   /apps/porter/api/plan/<id|new>        <- {ship, text, ask, days, at} or
::                                                 {ship, text, ask, once}, or DELETE
::    POST   /apps/porter/api/fact/<id|new>        <- {in, text}, or DELETE
::    POST   /apps/porter/api/alerts/<ship|off>    who hears when something's wrong
::    POST   /apps/porter/api/games/<off|easy|medium|hard>  how well it plays in gambit
::    POST   /apps/porter/api/body           <- {on, where, how, roam, who}
::
::  our body in a glurff, a browser logged in as us:
::    POST   /apps/porter/api/body/here      <- {rev, rooms, room, with, scene, said}
::                                           -> what to do, held until it's news
::    POST   /apps/porter/api/body/heard     <- {who, id, room, text, scene}, room chat
::
::  the worker, with "authorization: Bearer <key>":
::    POST   /porter/poll       <- {model, tools: [{name, about}], zone, watch}
::                              -> a job, or 204 after a while
::    POST   /porter/step/<id>  <- {use}, what it's using now. 410 if the job is gone
::    POST   /porter/done/<id>  <- {text, story, tokens, model} or {error}
::
::    POST   /porter/mind/<id>  held until the job is gone (410), or 204 after a while
::    POST   /porter/act/<id>   <- {do, ..}, a plan, a fact, a move or a game, from inside a job
::    POST   /porter/alerts     <- {now: {key: text}}, all that's wrong right now
::
::  in gambit, if it's installed, we play the ships on the list. whenever it's our
::  turn there's a job, after everyone who's talking to us: {id, play: the game,
::  side, level, ..}, and it's done with {move} or {draw: true}, and maybe {say}.
::
::  tools run beside the model; we only say which of them a job may use. skills
::  are instructions, kept here, that the model reads when one fits the job.
::
::  their messages are read and written as json, converted by the marks of the
::  tlon and noltbook that are installed, so none of their types are copied here.
::
/+  default-agent, dbug, server, fresh
|%
+$  versioned-state  $%(state-0 state-1 state-2 state-3 state-4 state-5 state-6 state-7)
+$  turn-of  [who=?(%user %assistant) text=@t]
+$  job
  $:  id=@ud
      =ship
      in=@t                     ::  '' for a tlon dm, 'chat/~host/name' for a
                                ::  channel, 'nolt/id' and 'note/id' for a dm
                                ::  and a shared note in noltbook, 'room/id' for
                                ::  a room of the glurff our body is in.
                                ::  'game/id' for our turn in a game
      text=@t
      msg=@t                    ::  tlon's id for the message
      top=(unit @t)             ::  the message whose thread it's in
      came=@da
      taken=(unit @da)
      tries=@ud
      used=(list @t)            ::  tools and skills so far, newest first
      pics=(list @t)            ::  addresses of pictures that came with it
  ==
::  a plan comes round at a time of day in the worker's time zone, or just once.
::  days count from sunday, at is minutes. asked of the model, or said as it is
::
+$  rule   [days=(list @ud) at=@ud]
+$  plan   [=ship text=@t ask=? rule=(unit rule) next=@da]
::  what it's been asked to remember, for one place, or for all dms if in is ''
::
+$  fact   [in=@t text=@t]
+$  entry  [=ship in=@t came=@da took=@dr tokens=@ud bad=@t used=(list @t)]
+$  reach  ?(%off %dm %all)     ::  nowhere, in dms, or in channels as well
+$  skill  [when=@t text=@t =reach]
+$  conf   [prompt=@t max=@ud keep=@ud]
::  our body, if it has one. where is the room it keeps to, '' for the open area
::  and '*' for one after another. who is the one to follow, or else the nearest.
::  pin isn't 0 if it should stay right where it was when it got that order.
::  scene is what's around it, in words for the model
::
+$  how    ?(%wander %stay %follow)
+$  words  [id=@ud room=@t to=@t text=@t came=@da]
+$  figure
  $:  who=(unit ship)
      pin=@ud
      scene=@t
      figure-5
  ==
+$  figure-5
  $:  on=?
      where=@t
      =how
      roam=@ud
      spots=(list [id=@t name=@t])
      room=@t
      with=(list ship)
      seen=@da
      held=(unit [eyre-id=@ta rev=@ud])
      say=(list words)                     ::  to be said in a room, oldest first
  ==
::  the games we play in gambit. n is one more than the moves there were when we
::  last made ours, at that moment; begun once we've said hello
::
+$  grade    ?(%off %easy %medium %hard)
+$  rounds   (map @t [n=@ud at=@da begun=?])
+$  state-7  [%7 level=grade playing=rounds =figure minding=(unit [id=@ud eyre-id=@ta]) body]
+$  state-6  [%6 =figure minding=(unit [id=@ud eyre-id=@ta]) body]
+$  state-5  [%5 figure=figure-5 minding=(unit [id=@ud eyre-id=@ta]) body]
+$  state-4  [%4 minding=(unit [id=@ud eyre-id=@ta]) body]  ::  the open request about a job
+$  state-3  [%3 body]
+$  body
  $:  allow=(set ship)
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
      zone=(list [from=@da off=@ud])       ::  minutes from utc plus a day, by date
      plans=(map @ud plan)
      wake=(unit @da)                      ::  the timer for the next plan
      facts=(map @ud fact)
      recent=(map @t [at=@da pics=(list @t)])  ::  pictures to ask more about
      watch=_|                             ::  the worker looks out for trouble
      alert=(unit ship)                    ::  who hears about it
      wrong=(map @t @t)                    ::  what's wrong now
      gone=(unit @da)                      ::  the timer that misses the worker
      lost=_|
  ==
::  before plans
::
+$  job-2
  $:  id=@ud  =ship  in=@t  text=@t  msg=@t  top=(unit @t)
      came=@da  taken=(unit @da)  tries=@ud  used=(list @t)
  ==
+$  state-2
  $:  %2
      allow=(set ship)
      open=_&
      rooms=_&                             ::  answer mentions in channels too
      key=(unit @uvI)           ::  hash of the worker's key
      =conf
      chats=(map @t (list turn-of))        ::  by ship or channel, newest first
      jobs=(list job-2)                     ::  oldest first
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
++  quiet      ~m20
++  max-games  10
++  patience   ~m30     ::  before a move that wasn't taken is tried again
++  first-figure  `figure`[~ 0 '' & '' %wander 5 ~ '' ~ *@da ~ ~]
++  first-conf
  ^-  conf
  :+  'You are a helpful assistant in a chat app. Answer plainly and keep it short unless asked for more.'
    600
  12
--
%-  agent:dbug
=|  state-7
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
  =.  conf    first-conf
  =.  figure  first-figure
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
        (turn jobs.was |=(j=job-1 `job-2`[id.j ship.j in.j text.j msg.j top.j came.j taken.j tries.j ~]))
        (turn log.was |=(e=entry-1 `entry`[ship.e in.e came.e took.e tokens.e bad.e ~]))
        knocks.was  heard.was  seen.was  model.was  held.was  next.was  last.was
        ~  ~  ~
    ==
  =?  was  ?=(%2 -.was)
    =/  new=state-3  *state-3
    %=  new
      allow  allow.was  open  open.was  rooms  rooms.was  key  key.was
      conf  conf.was  chats  chats.was  log  log.was  knocks  knocks.was
      heard  heard.was  seen  seen.was  model  model.was  held  held.was
      next  next.was  last  last.was  kits  kits.was  tools  tools.was
      skills  skills.was
      jobs  (turn jobs.was |=(j=job-2 `job`[id.j ship.j in.j text.j msg.j top.j came.j taken.j tries.j used.j ~]))
    ==
  =?  was  ?=(%3 -.was)  [%4 ~ +.was]
  =?  was  ?=(%4 -.was)  [%5 `figure-5`[& '' %wander 5 ~ '' ~ *@da ~ ~] +.was]
  =?  was  ?=(%5 -.was)
    ::  whoever has a body running may steer it by asking
    ::
    =/  old=body  +>+.was
    =?  tools.old  !=(*@da seen.figure.was)  (~(put by tools.old) 'Body' %all)
    [%6 [~ 0 '' figure.was] minding.was old]
  =?  was  ?=(%6 -.was)  [%7 %off ~ +.was]
  ?>  ?=(%7 -.was)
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
  =?  held  =(held `i.t.path)  ~
  =?  minding  &(?=(^ minding) =(eyre-id.u.minding i.t.path))  ~
  =?  held.figure  &(?=(^ held.figure) =(eyre-id.u.held.figure i.t.path))  ~
  `this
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
      [%noltbook ~]
    ?+    -.sign  `this
        %kick  [[(wait:cor /listen ~s5)]~ this]
        %watch-ack
      ?~  p.sign  `this
      [[(wait:cor /listen ~m1)]~ this]
    ::
        %fact
      =^  cards  state  abet:(hear-note:cor cage.sign)
      [cards this]
    ==
  ::
      [%gambit ~]
    ?+    -.sign  `this
        %kick  [[(wait:cor /listen ~s5)]~ this]
        %fact
      ?.  ?=(%json p.cage.sign)  `this
      =^  cards  state  abet:hand:(look-at:cor !<(json q.cage.sign))
      [cards this]
    ==
  ::
      [?(%send %gambit) *]
    ?.  ?=([%poke-ack ~ *] sign)  `this
    %-  (slog leaf+"porter: refused {(spud wire)}" (scag 4 u.p.sign))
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
  ::
      [%mind @ ~]
    ?~  minding  `this
    ?.  =(eyre-id.u.minding i.t.wire)  `this
    :_  this(minding ~)
    (give-simple-payload:app:server i.t.wire [[204 ~] ~])
  ::
      [%body @ ~]
    =/  line  held.figure
    ?~  line  `this
    ?.  =(eyre-id.u.line i.t.wire)  `this
    :_  this(held.figure ~)
    (give-simple-payload:app:server i.t.wire [[204 ~] ~])
  ::
      [%plan ~]
    =^  cards  state  abet:ring:cor
    [cards this]
  ::
      [%gone ~]
    =^  cards  state  abet:miss:cor
    [cards this]
  ==
++  on-peek   on-peek:def
++  on-fail   on-fail:def
--
::
|_  [=bowl:gall dek=(list card)]
+*  cor  .
++  abet
  =.  cor  steer
  [(flop dek) state]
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
  =.  cor  listen-games:listen-notes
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
    (take-message u.who '' id top (story-text (get json 'content')) (story-pics (get json 'content')))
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
    (take-message u.who in id top u.text (story-pics (get json 'content')))
  ?^  set=(get res 'set')
    (say id ~ (get set 'essay'))
  =/  reply  (get res 'reply')
  =/  set    (get (get reply 'r-reply') 'set')
  =/  rid    (dotted (ident (get reply 'id')))
  ?:  |(?=(~ set) =('' rid))  cor
  =/  memo  (get set 'reply-essay')
  (say rid `id ?~(memo (get set 'memo') memo))
::
::  |noltbook
::
::  +noted: is it a place in noltbook? +private: is it between two ships?
::
++  noted    |=(in=@t |(=('nolt/' (end [3 5] in)) =('note/' (end [3 5] in))))
++  private  |=(in=@t |(=('' in) =('nolt/' (end [3 5] in))))
++  nolt     `path`/(scot %p our.bowl)/noltbook/(scot %da now.bowl)
++  listen-notes
  ^+  cor
  ?.  (tlon-up %noltbook)  cor
  ?:  (~(has by wex.bowl) [/noltbook our.bowl %noltbook])  cor
  (emit %pass /noltbook %agent [our.bowl %noltbook] %watch /notes)
::
++  hear-note
  |=  =cage
  ^+  cor
  ::  it says a great deal, but of a message only that there is one, so we go
  ::  and read it. not for ships that aren't on the list
  ::
  ?.  =(%noltbook-update p.cage)  cor
  ?.  ?=([%note-sidebar-signal *] q.q.cage)  cor
  =/  =tube:clay  .^(tube:clay %cc (weld nolt /noltbook-update/json))
  =/  sign  (get !<(json (tube q.cage)) 'note-sidebar-signal')
  =/  who=(unit ship)  (slaw %p (str (get sign 'author')))
  ?.  &(?=(^ who) =('message' (str (get sign 'kind'))))  cor
  ?:  =(u.who our.bowl)  cor
  =/  nid=@t   (str (get sign 'noteId'))
  =/  sent=@t  (cord-num (get sign 'time'))
  =/  kinds    (~(gas by *(map @t @t)) .^((list [@t @t]) %gx (weld nolt /note-ids/noun)))
  =/  kind     (~(gut by kinds) nid '')
  =/  dm=?     =('dm' kind)
  ?.  |(dm &(rooms |(=('group' kind) =('notebook' kind))))  cor
  ?.  (~(has in allow) u.who)
    ?.(dm cor (take-message u.who (cat 3 'nolt/' nid) sent ~ '' ~))
  =/  all  (arr (get .^(json %gx (weld nolt /api/notes/[nid]/json)) 'messages'))
  =/  new
    %+  skim  all
    |=  =json
    &(=(sent (cord-num (get json 'timestamp'))) =((scot %p u.who) (str (get json 'author'))))
  |-  ^+  cor
  ?~  new  cor
  =.  cor  (read-note u.who nid dm i.new)
  $(new t.new)
::
++  read-note
  |=  [who=ship nid=@t dm=? =json]
  ^+  cor
  ::  notices, like someone being removed, come under the host's name with no id
  ::
  =/  id=@t    (str (get json 'eid'))
  =/  text=@t  (no-pics (str (get json 'text')))
  ?:  |(=('' id) !=(~ (get json 'import')))  cor
  ?:  dm  (take-message who (cat 3 'nolt/' nid) id ~ text ~)
  =/  when=@da  (from-unix-ms:chrono:userlib (num (get json 'timestamp')))
  ?:  (lth when (sub now.bowl ~m15))  cor
  =/  said  (called our.bowl text)
  ?~  said  cor
  (take-message who (cat 3 'note/' nid) id ~ u.said ~)
::
++  cord-num  |=(=json ?:(?=([%n *] json) p.json ''))
::  +called: what was said to us, if we were named. people type our name here,
::  so a moon also goes by the part that's its own
::
++  called
  |=  [us=ship text=@t]
  ^-  (unit @t)
  =/  full   (slag 1 (scow %p us))
  =/  short  ?.(?=(%earl (clan:title us)) full (scag (fall (find "-" full) 0) full))
  =/  tap    (trip (trim-text text))
  =/  low    (cass tap)
  ?~  (find short low)  ~
  =/  sig  (lent (skim (scag 2 tap) |=(c=@ |(=('@' c) =('~' c)))))
  =/  at   (slag sig low)
  =/  n
    ?:  =(full (scag (lent full) at))    (lent full)
    ?:  =(short (scag (lent short) at))  (lent short)
    0
  ?:  =(0 n)  `(crip tap)
  =/  rest  (slag (add sig n) tap)
  |-  ^-  (unit @t)
  ?~  rest  `''
  ?:  |((lte i.rest ' ') =(',' i.rest) =(':' i.rest))  $(rest t.rest)
  `(crip rest)
::  +no-pics: a pasted picture is a very long address inside the text
::
++  no-pics
  |=  text=@t
  ^-  @t
  =/  n  (find "data:image/" (trip text))
  ?~(n text (cat 3 (end [3 u.n] text) '[picture]'))
::
++  send-note
  |=  [who=ship in=@t top=(unit @t) story=json]
  ^+  cor
  =,  enjs:format
  =/  text  (trim-text (story-text story))
  =?  text  !(private in)  (rap 3 '@' (scot %p who) ' ' text ~)
  =/  answers=(unit @uv)  ?~(top ~ (slaw %uv u.top))
  =/  =tube:clay  .^(tube:clay %cc (weld nolt /json/noltbook-api))
  =/  =json
    %-  pairs
    :~  action+s+'post-message'
        app+(pairs ~[desk+s+'porter' title+s+'Porter'])
        :-  'data'
        %-  pairs
        :*  ['noteId' s+(rsh [3 5] in)]
            text+s+text
            ?~(answers ~ ['replyToEid' s+(scot %uv u.answers)]~)
        ==
    ==
  (emit %pass /send/noltbook-api %agent [our.bowl %noltbook] %poke %noltbook-api (tube !>(json)))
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
  |=  [who=ship in=@t id=@t top=(unit @t) text=@t pics=(list @t)]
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
    ?:  (private in)  cor
    (send who in (spot in id top) (plain 'Yes?'))
  =/  said  (crip (cass (trip text)))
  ?:  =('/stop' said)
    =^  n  cor  (halt who in)
    %^  send  who  in
    :-  (spot in id top)
    %-  plain
    ?:  =(0 n)  'There\'s nothing to stop.'
    ?:(=(1 n) 'Stopped.' (rap 3 'Stopped all ' (scot %ud n) '.' ~))
  ?:  =('/new' said)
    =.  chats  (~(del by chats) (place who in))
    =.  recent  (~(del by recent) (place who in))
    (send who in (spot in id top) (plain 'Starting over.'))
  =/  to   (order said)
  =/  may  (~(gut by tools) 'Body' %off)
  ?:  &(?=(^ to) awake ?:((private in) !?=(%off may) ?=(%all may)))
    =^  res  cor  (go who u.to)
    (send who in (spot in id top) (plain ?:(?=(%& -.res) p.res 'I can\'t do that right now.')))
  =/  talk     (skip jobs |=(j=job (gamely in.j)))
  =/  waiting  (lent (skim talk |=(j=job =(ship.j who))))
  ?:  (gte waiting max-wait)
    (send who in (spot in id top) (plain 'I still have five of your messages to answer. Try again after those.'))
  =/  =job  [next who in text id top now.bowl ~ 0 ~ pics]
  =/  ahead  (lent talk)
  =/  here   online
  =.  next  +(next)
  =.  jobs  (join-in job)
  =?  cor  &(=(0 waiting) !here)
    (send who in (spot in id top) (plain 'The model is offline right now. I\'ll answer when it\'s back.'))
  =?  cor  !=(0 ahead)  (eyes job `'⏳')
  ::  only worth words if it's someone else they're waiting for
  ::
  =?  cor  &(here (private in) =(0 waiting) !=(0 ahead))
    %^  send  who  in
    :-  (spot in id top)
    %-  plain
    ?:  =(1 ahead)  'I\'m busy with someone else\'s question. You\'re next.'
    (rap 3 'I\'m busy, there are ' (scot %ud ahead) ' questions before yours.' ~)
  hand
::  +halt: drop all that a ship has going or waiting in one place
::
++  halt
  |=  [who=ship in=@t]
  ^-  [@ud _cor]
  =/  mine  (skim jobs |=(j=job &(=(who ship.j) =(in in.j))))
  :-  (lent mine)
  |-  ^+  cor
  ?~  mine  cor
  =.  cor  (note i.mine 0 'stopped')
  =.  cor  (eyes i.mine ~)
  =.  cor  (drop-job id.i.mine)
  $(mine t.mine)
::  +place: whose memory it is. every channel has its own, so that nothing said
::  in a dm can come up in front of others
::
++  place  |=([who=ship in=@t] ?:((private in) (scot %p who) in))
::  +spot: the thread to answer in. notebooks and galleries get comments
::
++  spot
  |=  [in=@t id=@t top=(unit @t)]
  ^-  (unit @t)
  ?^  top  top
  ?:  |((private in) =('chat/' (end [3 5] in)))  ~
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
  ?:  (noted in)  (send-note who in top story)
  ?:  (roomy in)  (send-room who in top story)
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
::  +eyes: a mark on a message that waits or is being answered. a new one takes
::  the place of the old, and it's gone when we're done
::
++  eyes
  |=  [=job face=(unit @t)]
  ^+  cor
  ::  noltbook and glurff's rooms have no reactions
  ::
  ?:  |(=('' msg.job) (noted in.job) (roomy in.job))  cor
  =,  enjs:format
  =/  me  (ship-json our.bowl)
  ?:  =('' in.job)
    ?~  face  (act ship.job '' top.job msg.job 'del-react' me)
    (act ship.job '' top.job msg.job 'add-react' (pairs ~[author+me react+s+u.face]))
  =/  who=(list [@t json])  ~[id+s+msg.job ship+me]
  ?~  face  (act ship.job in.job top.job msg.job 'del-react' (pairs who))
  (act ship.job in.job top.job msg.job 'add-react' (pairs [react+s+u.face who]))
::
::  |body
::
++  roomy  |=(in=@t =('room/' (end [3 5] in)))
::  +orders: what our body should know. rev changes when any of it does
::
++  orders
  ^-  [rev=@ud =json]
  =/  who=(unit ship)
    =/  j  (skim jobs |=(j=job &(!=('' msg.j) |((noted in.j) (roomy in.j)))))
    ?~(j ~ `ship.i.j)
  =,  enjs:format
  =/  =json
    %-  pairs
    :~  on+b+on.figure
        where+s+where.figure
        how+s+how.figure
        roam+(numb roam.figure)
        who+?~(who.figure ~ (ship-json u.who.figure))
        pin+(numb pin.figure)
        asked+?~(who ~ (ship-json u.who))
        friends+a+(turn ~(tap in allow) ship-json)
        :-  'say'
        :-  %a
        %+  turn  say.figure
        |=(w=words (pairs ~[id+(numb id.w) room+s+room.w to+s+to.w text+s+text.w]))
    ==
  =/  rev=@ud  (mug json)
  [rev (pairs ~[rev+(numb rev) orders+json])]
::  +steer: answer our body's open request once there's something new in it
::
++  steer
  ^+  cor
  =/  line  held.figure
  ?~  line  cor
  =/  now  orders
  ?:  =(rev.now rev.u.line)  cor
  =.  held.figure  ~
  (give eyre-id.u.line (json-response:gen:server json.now))
::
++  body-here
  |=  [eyre-id=@ta =json]
  ^+  cor
  =/  said  (turn (scag 50 (arr (get json 'said'))) num)
  =/  line  held.figure
  =?  cor  ?=(^ line)  (code eyre-id.u.line 204)
  =.  figure
    %=  figure
      seen   now.bowl
      room   (end [3 100] (str (get json 'room')))
      scene  (look json)
      with   (murn (scag 50 (arr (get json 'with'))) |=(j=^json (slaw %p (str j))))
      held   `[eyre-id (num (get json 'rev'))]
      say    %+  skip  say.figure
             |=(w=words |((lien said |=(n=@ud =(n id.w))) (gth now.bowl (add came.w ~m5))))
      spots  =;  now  ?~(now spots.figure now)
             %+  murn  (scag 100 (arr (get json 'rooms')))
             |=  j=^json
             =/  id  (str (get j 'id'))
             ?:  |(=('' id) (gth (met 3 id) 100))  ~
             `[id (end [3 100] (str (get j 'name')))]
    ==
  (emit (wait /body/[eyre-id] hold-for))
::
++  look
  |=  =json
  =/  scene  (str (get json 'scene'))
  ?:((gth (met 3 scene) 8.000) '' scene)
::
++  awake  (lth (sub now.bowl (min now.bowl seen.figure)) ~s75)
::  +around: for the model, where our body is
::
++  around
  ^-  @t
  ?.  awake  ''
  ?.  on.figure  '\0a\0a[Not from them, but from your own body: it isn\'t in the Glurff now, it has left.]'
  ?:  =('' scene.figure)  '\0a\0a[Not from them, but from your own body: it isn\'t in the Glurff at the moment, so you can\'t see what\'s there.]'
  (rap 3 '\0a\0a[Not from them, but what you see through your own body right now. It\'s up to date, so no tool is needed for it, and only of use if it matters for the answer. ' scene.figure ']' ~)
::  +find-room: by id or name, or by part of a name
::
++  find-room
  |=  name=@t
  ^-  (unit [id=@t name=@t])
  =/  low  |=(t=@t =/(c (cass (trip t)) ?:(?=([%'%' *] c) t.c c)))
  =/  want  (low name)
  ?~  want  ~
  =/  same  (skim spots.figure |=([id=@t n=@t] |(=(id name) =(want (low n)))))
  ?^  same  `i.same
  =/  part  (skim spots.figure |=([id=@t n=@t] ?=(^ (find want (low n)))))
  ?~(part ~ `i.part)
::  +go: an order for our body. what to say to it, or an error
::
++  go
  |=  [who=ship act=@t name=@t]
  ^-  [(each @t @ud) _cor]
  ?.  awake  [[%| 409] cor]
  =/  to=(unit [id=@t name=@t])
    ?:  =('' name)  `['' '']
    ?:  =('open area' name)  `['' 'the open area']
    ?:  =('room to room' name)  `['*' 'one room after another']
    (find-room name)
  ?~  to  [[%| 404] cor]
  =/  out  =('' scene.figure)
  =/  say
    |=  text=@t
    ^-  (each @t @ud)
    [%& ?.(out text (cat 3 text ' I\'m not in the Glurff at the moment though, so that\'s for when I am.'))]
  ?+    act  [[%| 400] cor]
      %follow
    [(say 'Right behind you.') cor(figure figure(on &, how %follow, who `who, pin 0))]
  ::
      %wait
    :-  (say 'Staying here.')
    cor(next +(next), figure figure(on &, how %stay, where room.figure, pin next))
  ::
      %go
    ?:  =('' name)  [[%| 404] cor]
    =/  how  ?:(|(?=(%follow how.figure) =('*' id.u.to)) %wander how.figure)
    [(say (rap 3 'On my way to ' name.u.to '.' ~)) cor(figure figure(on &, where id.u.to, how how, pin 0))]
  ::
      %wander
    =/  here  ?:(|(?=(%follow how.figure) !=(0 pin.figure)) room.figure where.figure)
    [(say 'Off for a wander.') cor(figure figure(on &, how %wander, pin 0, where ?:(=('' name) here id.u.to)))]
  ::
      %leave   [[%& 'Heading home.'] cor(figure figure(on |))]
      %return  [[%& 'Coming back, give me half a minute.'] cor(figure figure(on &))]
  ==
::  +do-move: the model was asked to go somewhere
::
++  do-move
  |=  [eyre-id=@ta =job =json]
  ^+  cor
  =^  res  cor  (go ship.job (str (get json 'how')) (str (get json 'room')))
  ?:  ?=(%| -.res)  (code eyre-id p.res)
  (give eyre-id (json-response:gen:server (pairs:enjs:format ~[done+s+p.res])))
::  +order: is this plainly an order? then it needs no model, which can take
::  half a minute. anything put less plainly is the model's to work out
::
++  order
  |=  said=@t
  ^-  (unit [act=@t name=@t])
  =/  t=tape  (trip said)
  =.  t  |-(?~(t ~ ?.((lien ".!?, " |=(c=@ =(c (rear t)))) t $(t (snip `tape`t)))))
  =/  cut   |=([a=tape t=tape] ?.(=(a (scag (lent a) t)) t (slag (lent a) t)))
  =/  tail  |=([a=tape t=tape] (flop (cut (flop a) (flop t))))
  =.  t  (tail " please" (cut "please " t))
  =/  is  |=(l=(list tape) (lien l |=(a=tape =(a t))))
  ?:  (is "follow me" "follow" "come with me" "come here" ~)  `['follow' '']
  ?:  (is "wait here" "wait" "stay here" "stay" "stop following me" "stop following" ~)  `['wait' '']
  ?:  (is "wander" "wander around" "walk around" ~)  `['wander' '']
  ?:  (is "go home" "leave" ~)  `['leave' '']
  ?:  (is "come back" ~)  `[?:(on.figure 'follow' 'return') '']
  ?:  (is "go room to room" "go from room to room" ~)  `['go' 'room to room']
  ?.  =("go to " (scag 6 t))  ~
  =/  name  (cut "the " (slag 6 t))
  ?:  =("open area" name)  `['go' 'open area']
  =/  low  |=(a=@t (cut "%" (cass (trip a))))
  =/  all  (skim spots.figure |=([id=@t n=@t] |(=((low n) (cut "%" name)) =((low n) (cut "%" (tail " room" name))))))
  ?~(all ~ `['go' id.i.all])
::
++  body-heard
  |=  =json
  ^+  cor
  ?.  rooms  cor
  =/  who   (slaw %p (str (get json 'who')))
  =/  id    (end [3 100] (str (get json 'id')))
  =/  room  (end [3 100] (str (get json 'room')))
  =.  figure  figure(scene (look json), room room, seen now.bowl)
  ?:  |(?=(~ who) =('' id) =('' room))  cor
  ?:  =(u.who our.bowl)  cor
  =/  said  (called our.bowl (no-pics (str (get json 'text'))))
  ?~  said  cor
  (take-message u.who (cat 3 'room/' room) id ~ u.said ~)
::
++  send-room
  |=  [who=ship in=@t top=(unit @t) story=json]
  ^+  cor
  =/  text  (rap 3 '@' (scot %p who) ' ' (trim-text (story-text story)) ~)
  =.  say.figure
    (scag 20 (snoc say.figure [next (rsh [3 5] in) (fall top '') text now.bowl]))
  cor(next +(next))
::
++  figure-json
  ^-  json
  =,  enjs:format
  ?:  =(*@da seen.figure)  ~
  %-  pairs
  :~  on+b+on.figure
      where+s+where.figure
      how+s+how.figure
      roam+(numb roam.figure)
      who+?~(who.figure ~ (ship-json u.who.figure))
      here+b+awake
      out+b+=('' scene.figure)
      room+s+room.figure
      with+a+(turn with.figure ship-json)
      spots+a+(turn spots.figure |=([id=@t name=@t] (pairs ~[id+s+id name+s+name])))
  ==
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
  ?:  &((gamely in.job) !can-play)  cor
  ::  the game may have ended, or been called off
  ::
  ?:  &((gamely in.job) !(my-turn (table in.job)))  hand(jobs t.todo)
  =.  jobs  [job(taken `now.bowl, tries +(tries.job)) t.todo]
  =.  held  ~
  =.  cor  ?.(=(0 tries.job) cor (eyes job `'👀'))
  (give eyre-id (json-response:gen:server ?:((gamely in.job) (play-json job) (job-json job))))
::
++  job-json
  |=  =job
  ^-  json
  =,  enjs:format
  =/  line
    |=  [who=@t text=@t]
    (pairs ~[role+s+who content+s+text])
  =/  said  (flop (scag keep.conf (~(gut by chats) (place ship.job in.job) ~)))
  =/  spot=@t  (place ship.job in.job)
  =/  old  (~(get by recent) spot)
  =/  pics=(list @t)
    ?:  |(?=(^ pics.job) ?=(~ old))  pics.job
    ?:((gth (sub now.bowl (min now.bowl at.u.old)) ~m5) ~ pics.u.old)
  =/  may  |=(=reach ?:((private in.job) !?=(%off reach) ?=(%all reach)))
  %-  pairs
  :~  id+(numb id.job)
      max+(numb max.conf)
      tools+a+(weld `(list json)`?.(can-play ~ ~[s+'Games']) `(list json)`(murn ~(tap by tools) |=([name=@t =reach] ?.(&((may reach) |(!=('Body' name) awake)) ~ `s+name))))
      :-  'skills'
      :-  %a
      %+  murn  ~(tap by skills)
      |=  [name=@t =skill]
      ?.  (may reach.skill)  ~
      `(pairs ~[name+s+name when+s+when.skill text+s+text.skill])
      scheduled+b+=('' msg.job)
      pics+a+(turn pics |=(u=@t s+u))
      :-  'facts'
      :-  %a
      ?.  (may (~(gut by tools) 'Memory' %off))  ~
      %+  murn  (sort ~(tap by facts) |=([a=[n=@ *] b=[n=@ *]] (lth n.a n.b)))
      |=  [n=@ud =fact]
      ?.  |(=(in.fact spot) &(=('' in.fact) (private in.job)))  ~
      `(pairs ~[id+(numb n) text+s+text.fact])
      :-  'messages'
      :-  %a
      %+  weld
        :_  (turn said |=(t=turn-of (line who.t text.t)))
        %+  line  'system'
        %+  rap  3
        :~  prompt.conf  '\0a\0aYou are '  (scot %p our.bowl)
            ' on Urbit, talking with '  (scot %p ship.job)
            ?:  (private in.job)  '.'
            ?:  (roomy in.job)
              ' in the chat of the room you are in, where others can read. You only see the messages that mention you. Keep it short, like talk.'
            ' in a group channel that others can read. You only see the messages that mention you.'
            ?:  |(!awake =(~ spots.figure))  ''
            (rap 3 '\0a\0aYou have a body in a Glurff, a shared world on Urbit where people walk around as little characters. Its rooms, by name: ' (join ', ' (turn spots.figure |=([@ n=@t] n))))
        ==
      ::  what's around changes all the time. last, so the model can reuse its
      ::  work on what comes before
      ::
      ~[(line 'user' (cat 3 ?.(=('' msg.job) text.job (cat 3 'It\'s time for something I scheduled earlier. Do it now, without mentioning the schedule: ' text.job)) around))]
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
  =.  cor  ?:(&((tlon-up %chat) (tlon-up %channels)) listen listen-games:listen-notes)
  =.  zone
    %+  turn  (scag 8 (arr (get json 'zone')))
    |=  =^json
    [(from-unix-ms:chrono:userlib (num (get json 'from'))) (min 2.880 (num (get json 'off')))]
  =.  watch  =([%b &] (get json 'watch'))
  =.  cor  back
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
  =.  cor  sweep
  hand
::
::  |games
::
++  gamely     |=(in=@t =('game/' (end [3 5] in)))
++  gambit-up  (tlon-up %gambit)
++  can-play   &(!=(%off level) gambit-up (lien kits |=([n=@t @t] =('Games' n))))
++  gambit     `path`/(scot %p our.bowl)/gambit/(scot %da now.bowl)
++  table      |=(in=@t .^(json %gx (weld gambit /game/[(rsh [3 5] in)]/json)))
++  going      ^-((list json) ?.(gambit-up ~ (arr .^(json %gx (weld gambit /going/json)))))
++  do-gambit
  |=  l=(list [@t @t])
  (emit %pass /gambit/do %agent [our.bowl %gambit] %poke %json !>((pairs:enjs:format (turn l |=([k=@t v=@t] [k s+v])))))
::  +join-in: people first, then games
::
++  join-in
  |=  =job
  ^-  (list ^job)
  %+  weld  (snoc (skip jobs |=(j=^job (gamely in.j))) job)
  (skim jobs |=(j=^job (gamely in.j)))
++  listen-games
  ?.  &(!=(%off level) gambit-up)  cor
  ?:  (~(has by wex.bowl) [/gambit our.bowl %gambit])  cor
  (emit %pass /gambit %agent [our.bowl %gambit] %watch /bot)
::  +sweep: see to every game that isn't over, in case we missed something
::
++  sweep
  ^+  cor
  ?.  &(!=(%off level) gambit-up open)  cor
  =/  all  going
  =/  ids  (sy (turn all |=(g=json (str (get g 'id')))))
  =.  playing  (~(gas by *rounds) (skim ~(tap by playing) |=([id=@t *] (~(has in ids) id))))
  |-  ^+  cor
  ?~  all  cor
  $(all t.all, cor (look-at i.all))
::
++  my-side
  |=  g=json
  ^-  @t
  =/  is  |=(k=@t =((scot %p our.bowl) (str (get (get g k) 'ship'))))
  ?:((is 'w') 'w' ?:((is 'b') 'b' ''))
++  their  |=(me=@t ?:(=('w' me) 'b' 'w'))
++  foe    |=(g=json (slaw %p (str (get (get g (their (my-side g))) 'ship'))))
++  moves  |=(g=json (lent (arr (get g 'moves'))))
++  my-turn
  |=  g=json
  ?&  =([%b &] (get g 'ok'))
      =(~ (get g 'end'))
      =((my-side g) ?:(=(0 (mod (moves g) 2)) 'w' 'b'))
  ==
++  game-name
  |=  g=json
  ^-  @t
  =/  n  (str (get g 'game'))
  ?:(=('four' n) 'Connect Four' ?:(=('reversi' n) 'Reversi' n))
::  +chatter: a word about a game, in a dm
::
++  chatter
  |=  [who=ship text=@t]
  ?.  (tlon-up %chat)  cor
  (tell who text)
::  +look-at: how a game stands. what is there for us to do?
::
++  look-at
  |=  g=json
  ^+  cor
  ?:  |(=(%off level) !open)  cor
  =/  id   (str (get g 'id'))
  =/  me   (my-side g)
  =/  who  (foe g)
  ?:  |(=('' me) ?=(~ who))  cor
  ?.  (~(has in allow) u.who)  cor
  =/  in   (cat 3 'game/' id)
  =/  old  (~(get by playing) id)
  =/  end  (get g 'end')
  =/  ok   =([%b &] (get g 'ok'))
  =/  it   `[n=@ud at=@da begun=?]`(fall old [0 *@da |])
  ?.  =(~ end)
    =.  jobs  (skip jobs |=(j=job =(in.j in)))
    =.  cor   unmind
    =?  cor  &(ok =((their me) (str (get g 'again'))) =(~ (get g 'next')))
      (do-gambit ~[['id' id] ['do' 'again']])
    ?.  begun.it  cor(playing (~(del by playing) id))
    =.  playing  (~(del by playing) id)
    (chatter u.who (result g me))
  ?.  ok
    ?:  |(=(me (str (get g 'by'))) (gth (add at.it patience) now.bowl))  cor
    ?:  (gte ~(wyt by playing) max-games)  cor
    =.  playing  (~(put by playing) id [0 now.bowl |])
    (do-gambit ~[['id' id] ['do' 'join']])
  =?  cor  !begun.it
    (chatter u.who (rap 3 'You\'re on. ' (game-name g) ', and I\'m ' ?:(=('w' me) 'white, so I begin.' 'black, so you begin.') ~))
  =.  playing  (~(put by playing) id it(begun &))
  ?.  (my-turn g)  cor
  =/  n  +((moves g))
  ?:  &(=(n n.it) (gth (add at.it patience) now.bowl))  cor
  ?:  (lien jobs |=(j=job =(in.j in)))  cor
  =/  =job  [next u.who in (crip (a-co:co n)) '' ~ now.bowl ~ 0 ~ ~]
  cor(next +(next), jobs (snoc jobs job))
::
++  result
  |=  [g=json me=@t]
  ^-  @t
  =/  end   (get g 'end')
  =/  won   (str (get end 'won'))
  =/  how   (str (get end 'how'))
  =/  name  (game-name g)
  ?:  =('none' won)  (rap 3 'Our game of ' name ' was left unfinished.' ~)
  ?:  =('draw' won)  (rap 3 'A draw at ' name '. Again?' ~)
  ?:  =(me won)
    ?:  =('resign' how)  (rap 3 'Good game. I\'ll take the win at ' name '. Again?' ~)
    ?:  =('time' how)    (rap 3 'Your time ran out, so I win at ' name '. Again?' ~)
    (rap 3 'I win at ' name '. Good game. Again?' ~)
  ?:  =('time' how)  (rap 3 'I ran out of time, so you win at ' name '. Again?' ~)
  (rap 3 'You beat me at ' name '. Well played. Again?' ~)
::
++  play-json
  |=  =job
  ^-  json
  =/  g  (table in.job)
  %-  pairs:enjs:format
  :~  id+(numb:enjs:format id.job)
      play+g
      side+s+(my-side g)
      level+s+level
      us+(ship-json our.bowl)
      them+(ship-json ship.job)
      prompt+s+prompt.conf
  ==
::  +answered: don't ask for this move again for a while
::
++  answered
  |=  =job
  =/  id  (rsh [3 5] in.job)
  =/  it  (~(get by playing) id)
  ?~  it  cor
  cor(playing (~(put by playing) id u.it(n (fall (rush text.job dem) 0), at now.bowl)))
::
++  played
  |=  [=job =json]
  ^+  cor
  =/  id    (rsh [3 5] in.job)
  =/  move  (str (get json 'move'))
  =/  draw  =([%b &] (get json 'draw'))
  =/  why   (str (get json 'error'))
  ?:  &(=('' move) !draw)  (fail job ?:(=('' why) 'no move' why))
  =.  cor  (note job (num (get json 'tokens')) '')
  =.  cor  (drop-job:(answered job) id.job)
  =.  cor
    ?:  draw  (do-gambit ~[['id' id] ['do' 'draw']])
    (do-gambit ~[['id' id] ['do' 'move'] ['m' (end [3 32] move)]])
  =/  say  (trim-text (end [3 400] (str (get json 'say'))))
  ?:(=('' say) cor (chatter ship.job say))
::  +do-game: someone we're talking with wants a game, or to know how theirs stand
::
++  do-game
  |=  [eyre-id=@ta =job =json]
  ^+  cor
  ?:  |(!can-play =('' msg.job))  (code eyre-id 403)
  =/  all  (skim going |=(g=^json =((foe g) `ship.job)))
  ?:  =('games' (str (get json 'do')))
    (give eyre-id (json-response:gen:server a+(turn all |=(g=^json (pairs:enjs:format ~[play+g side+s+(my-side g)])))))
  =/  game  (str (get json 'game'))
  ?.  ?=(?(%chess %checkers %four %reversi) game)  (code eyre-id 400)
  =/  side  (str (get json 'side'))
  =/  asked  (skim all |=(g=^json !=([%b &] (get g 'ok'))))
  ?:  |((gte (lent asked) 3) (gte ~(wyt by playing) max-games))  (code eyre-id 409)
  =.  cor  (do-gambit ~[['do' 'new'] ['vs' (scot %p ship.job)] ['game' game] ['side' ?:(?=(?(%w %b) side) side '')]])
  (give eyre-id (json-response:gen:server (pairs:enjs:format ~[done+b+&])))
::
::  |plans
::
::  +local: this moment on the clocks where the worker is, a day ahead
::
++  local
  |=  =time
  ^-  @da
  =/  off=@ud  1.440
  |-  ^-  @da
  ?~  zone  (add time (mul off ~m1))
  ?:  (gth from.i.zone time)  (add time (mul off ~m1))
  $(off off.i.zone, zone t.zone)
::  +after: when a rule next comes round. the clocks may change in between, so
::  the first guess is put right with the offset of the day itself
::
++  after
  |=  [=rule from=@da]
  ^-  @da
  =/  day  (sub (local from) ~d1)
  =.  day  (sub day (mod day ~d1))
  =|  n=@ud
  |-  ^-  @da
  =/  want=@da  (add day (add (mul n ~d1) (mul at.rule ~m1)))
  =/  guess=@da  (sub (add want ~d1) (sub (local from) from))
  =/  when=@da   (sub (add want ~d1) (sub (local guess) guess))
  =/  week  (mod (add 4 (div (sub want ~1970.1.1) ~d1)) 7)
  ?:  &((gth when from) (lien days.rule |=(d=@ud =(d week))))  when
  ?:  (gth n 8)  (add from ~d1)
  $(n +(n))
::  +set-alarm: one timer, for whichever plan is first
::
++  set-alarm
  ^+  cor
  =/  want=(unit @da)
    ?.  open  ~
    %+  roll  ~(val by plans)
    |=  [=plan min=(unit @da)]
    ?~(min `next.plan `(^min u.min next.plan))
  ?:  =(want wake)  cor
  =/  old  wake
  =?  cor  ?=(^ old)  (emit %pass /plan %arvo %b %rest u.old)
  =.  wake  want
  ?~(want cor (emit %pass /plan %arvo %b %wait u.want))
::  +ring: do what's due. what came due while we were off is done once, late
::
++  ring
  ^+  cor
  =/  old  wake
  =?  cor  &(?=(^ old) (gth u.old now.bowl))  (emit %pass /plan %arvo %b %rest u.old)
  =.  wake  ~
  ?.  open  cor
  =/  due  (skim ~(tap by plans) |=([@ =plan] (lte next.plan now.bowl)))
  =.  due  (sort due |=([a=[n=@ud =plan] b=[n=@ud =plan]] (lth next.plan.a next.plan.b)))
  |-  ^+  cor
  ?~  due  hand:set-alarm
  =/  [n=@ud =plan]  i.due
  =.  plans
    ?~  rule.plan  (~(del by plans) n)
    (~(put by plans) n plan(next (after u.rule.plan now.bowl)))
  =.  cor
    ?.  (~(has in allow) ship.plan)  cor
    ?.  ask.plan  (tell ship.plan (cat 3 'Reminder: ' text.plan))
    ::  if the model is behind, once is enough
    ::
    ?:  (lien jobs |=(j=job &(=('' msg.j) =(ship.j ship.plan) =(text.j text.plan))))  cor
    =/  =job  [next ship.plan '' text.plan '' ~ now.bowl ~ 0 ~ ~]
    cor(next +(next), jobs (join-in job))
  $(due t.due)
::  +tell: say something first, and remember it in case they answer
::
++  tell
  |=  [who=ship text=@t]
  ^+  cor
  =/  spot  (scot %p who)
  =.  chats  (~(put by chats) spot (scag 40 `(list turn-of)`[[%assistant text] (~(gut by chats) spot ~)]))
  (send who '' ~ (plain text))
::  +read-plan: from the page or from the model
::
++  read-plan
  |=  [who=ship =json]
  ^-  (unit plan)
  =/  text  (trim-text (str (get json 'text')))
  =/  ask   =([%b &] (get json 'ask'))
  =/  days  (skim (turn (scag 7 (arr (get json 'days'))) num) |=(d=@ud (lth d 7)))
  =/  at    (num (get json 'at'))
  ?:  |(=('' text) (gth (met 3 text) 1.000) (gte at 1.440))  ~
  ?^  days
    =/  =rule  [days at]
    `[who text ask `rule (after rule now.bowl)]
  =/  once  (from-unix-ms:chrono:userlib (num (get json 'once')))
  ?:  |((lth once (sub now.bowl ~m1)) (gth once (add now.bowl ~d3660)))  ~
  `[who text ask ~ once]
::
++  plan-json
  |=  [n=@ud =plan]
  ^-  json
  =,  enjs:format
  %-  pairs
  :~  id+(numb n)
      ship+(ship-json ship.plan)
      text+s+text.plan
      ask+b+ask.plan
      days+?~(rule.plan ~ a+(turn days.u.rule.plan numb))
      at+?~(rule.plan ~ (numb at.u.rule.plan))
      next+(numb (unm:chrono:userlib next.plan))
  ==
::  +do-act: the model wants a plan or a fact kept, changed or dropped. it can
::  only reach those of the ship, or the place, that it's talking with
::
++  do-act
  |=  [eyre-id=@ta id=@ud =json]
  ^+  cor
  =,  enjs:format
  =.  seen  now.bowl
  =/  found  (skim jobs |=(j=job &(=(id.j id) ?=(^ taken.j))))
  ?~  found  (code eyre-id 410)
  =/  =job  i.found
  =/  what  (str (get json 'do'))
  =/  n     (num (get json 'id'))
  =/  spot  (place ship.job in.job)
  ?:  ?=(?(%game %games) what)  (do-game eyre-id job json)
  =/  kit   ?:(?=(%move what) 'Body' ?:(?=(?(%note %unnote) what) 'Memory' 'Reminders'))
  =/  may   (~(gut by tools) kit %off)
  ::  a scheduled job that could make plans might never stop
  ::
  ?:  ?|  &(=('' msg.job) !=('Body' kit))
          ?=(%off may)
          &(!(private in.job) !&(!=('Reminders' kit) ?=(%all may)))
      ==
    (code eyre-id 403)
  ?+    what  (code eyre-id 400)
      %move  (do-move eyre-id job json)
      %plan
    =/  new  (read-plan ship.job json)
    ?~  new  (code eyre-id 400)
    ?:  (gte (lent (skim ~(val by plans) |=(=plan =(ship.plan ship.job)))) 30)  (code eyre-id 409)
    =/  k  next
    =.  next   +(next)
    =.  plans  (~(put by plans) k u.new)
    =.  cor    set-alarm
    (give eyre-id (json-response:gen:server (plan-json k u.new)))
  ::
      %plans
    =/  mine  (skim ~(tap by plans) |=([@ =plan] =(ship.plan ship.job)))
    (give eyre-id (json-response:gen:server a+(turn mine plan-json)))
  ::
      %unplan
    =/  old  (~(get by plans) n)
    ?~  old  (code eyre-id 404)
    ?.  =(ship.u.old ship.job)  (code eyre-id 404)
    =.  plans  (~(del by plans) n)
    =.  cor    set-alarm
    (give eyre-id (json-response:gen:server (plan-json n u.old)))
  ::
      %note
    =/  text  (trim-text (str (get json 'text')))
    ?:  |(=('' text) (gth (met 3 text) 500))  (code eyre-id 400)
    ?:  (gte (lent (skim ~(val by facts) |=(=fact =(in.fact spot)))) 40)  (code eyre-id 409)
    =/  k  next
    =.  next   +(next)
    =.  facts  (~(put by facts) k [spot text])
    (give eyre-id (json-response:gen:server (pairs ~[id+(numb k) text+s+text])))
  ::
      %unnote
    =/  old  (~(get by facts) n)
    ?~  old  (code eyre-id 404)
    ?.  |(=(in.u.old spot) &(=('' in.u.old) (private in.job)))  (code eyre-id 404)
    =.  facts  (~(del by facts) n)
    (give eyre-id (json-response:gen:server (pairs ~[id+(numb n) text+s+text.u.old])))
  ==
::
::  |alerts
::
++  trouble
  |=  =json
  ^+  cor
  =.  seen  now.bowl
  =/  now=(map @t @t)
    ?.  ?=([%o *] json)  ~
    %-  ~(gas by *(map @t @t))
    (turn (scag 50 ~(tap by p.json)) |=([k=@t v=^json] [(end [3 100] k) (end [3 300] (str v))]))
  =/  new   (skip ~(tap by now) |=([k=@t *] (~(has by wrong) k)))
  =/  over  (skip ~(tap by wrong) |=([k=@t *] (~(has by now) k)))
  =.  wrong  now
  ?:  &(?=(~ new) ?=(~ over))  cor
  %-  warn
  %+  join-lines
    (turn new |=([* v=@t] v))
  (turn over |=([* v=@t] (cat 3 'Over: ' v)))
::
++  warn
  |=  text=@t
  ^+  cor
  ?.  &(open ?=(^ alert))  cor
  ?.  (~(has in allow) u.alert)  cor
  (tell u.alert text)
::
++  join-lines
  |=  [a=(list @t) b=(list @t)]
  ^-  @t
  (of-wain:format (weld a b))
::  +miss: has the worker gone quiet? one check that moves itself along, so
::  that a poll doesn't have to set a timer
::
++  miss
  ^+  cor
  =/  was  gone
  =.  gone  ~
  ?~  alert  cor
  =/  due  (add seen quiet)
  ?:  (gth due now.bowl)
    =.  gone  `due
    (emit %pass /gone %arvo %b %wait due)
  ::  if we were the one that was away, give it time to come back
  ::
  ?:  &(?=(^ was) (gth now.bowl (add u.was ~m5)))
    =.  gone  `(add now.bowl quiet)
    (emit %pass /gone %arvo %b %wait (add now.bowl quiet))
  =.  lost  &
  (warn 'I haven\'t heard from the model\'s computer for 20 minutes. It may be down.')
::  +back: the worker is here
::
++  back
  ^+  cor
  =/  was  lost
  =.  lost  |
  =?  cor  was  (warn 'The model\'s computer is back.')
  ?:  |(=(~ alert) !=(~ gone))  cor
  =.  gone  `(add now.bowl quiet)
  (emit %pass /gone %arvo %b %wait (add now.bowl quiet))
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
  =.  jobs  (skip jobs |=(j=job =(id.j id)))
  unmind
::  +mind: the worker wants to hear at once if a job is called off
::
++  mind
  |=  [eyre-id=@ta id=@ud]
  ^+  cor
  =.  seen  now.bowl
  =/  old  minding
  =?  cor  ?=(^ old)  (code eyre-id.u.old 204)
  =.  minding  `[id eyre-id]
  =.  cor  unmind
  ?~  minding  cor
  (emit (wait /mind/[eyre-id] hold-for))
::
++  unmind
  ^+  cor
  =/  old  minding
  ?~  old  cor
  ?:  (lien jobs |=(j=job =(id.j id.u.old)))  cor
  =.  minding  ~
  (code eyre-id.u.old 410)
::
++  fail
  |=  [=job why=@t]
  ^+  cor
  =.  cor  (note job 0 (end [3 200] why))
  ?:  (gamely in.job)  (drop-job:(answered job) id.job)
  =.  cor  (eyes job ~)
  =.  cor  (drop-job id.job)
  =/  text  ?.(=('' msg.job) 'Sorry, I couldn\'t answer that one.' (cat 3 'Sorry, I couldn\'t do this: ' text.job))
  (send ship.job in.job (spot in.job msg.job top.job) (plain text))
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
  ?:  (gamely in.job)  (played job json)
  =/  text=@t  (trim-text (str (get json 'text')))
  ?:  =('' text)
    =/  why  (str (get json 'error'))
    (fail job ?:(=('' why) 'no answer' why))
  =.  cor  (note job (num (get json 'tokens')) '')
  =.  cor  (eyes job ~)
  =.  cor  (drop-job id)
  =.  chats
    %+  ~(put by chats)  (place ship.job in.job)
    %+  scag  40
    ^-  (list turn-of)
    :*  [%assistant (end [3 max-text] text)]
        [%user text.job]
        (~(gut by chats) (place ship.job in.job) ~)
    ==
  =?  recent  ?=(^ pics.job)
    (~(put by recent) (place ship.job in.job) [now.bowl pics.job])
  ::  noltbook and glurff show text as it is, so there it goes without formatting
  ::
  ?:  |((noted in.job) (roomy in.job))
    =/  flat  (str (get json 'plain'))
    (send ship.job in.job (spot in.job msg.job top.job) (plain ?:(=('' flat) text flat)))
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
      [%done @ ~]  =/  id  (rush i.t.t.site dem)
                   ?~  id  (code eyre-id 400)
                   =.  cor  (done u.id body)
                   (code eyre-id 204)
      [%act @ ~]   =/  id  (rush i.t.t.site dem)
                   ?~  id  (code eyre-id 400)
                   (do-act eyre-id u.id body)
      [%mind @ ~]  =/  id  (rush i.t.t.site dem)
                   ?~  id  (code eyre-id 400)
                   (mind eyre-id u.id)
      [%alerts ~]  =.  cor  (trouble (get body 'now'))
                   (code eyre-id 204)
      [%step @ ~]  =/  id  (rush i.t.t.site dem)
                   ?~  id  (code eyre-id 400)
                   =^  here  cor  (step u.id body)
                   (code eyre-id ?:(here 204 410))
    ==
  ?.  &(authenticated.req =(src our):bowl)
    (give eyre-id (login-redirect:gen:server request.req))
  ?.  ?=([%apps %porter *] site)  (code eyre-id 404)
  =/  site=(list @t)  t.t.site
  =?  site  ?=([%$ ~] site)  ~  ::  /apps/porter/ is the front page too (Glurff asks for it)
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
    =.  cor    unmind
    =.  plans  (~(gas by *(map @ud plan)) (skip ~(tap by plans) |=([@ =plan] =(ship.plan u.who))))
    =.  facts  (~(gas by *(map @ud fact)) (skip ~(tap by facts) |=([@ =fact] =(in.fact (scot %p u.who)))))
    =.  recent  (~(del by recent) (scot %p u.who))
    =?  alert  =(alert `u.who)  ~
    =.  cor    set-alarm
    (code eyre-id 204)
  ::
      [%api %open ?(%on %off) ~]
    =.  open  =(%on i.t.t.site)
    =.  cor  ?:(open ring set-alarm)
    (code eyre-id 204)
  ::
      [%api %rooms ?(%on %off) ~]
    =.  rooms  =(%on i.t.t.site)
    (code eyre-id 204)
  ::
      [%api %games grade ~]
    =/  new=grade  i.t.t.site
    =?  jobs  =(%off new)  (skip jobs |=(j=job (gamely in.j)))
    =?  cor  &(=(%off new) (~(has by wex.bowl) [/gambit our.bowl %gambit]))
      (emit %pass /gambit %agent [our.bowl %gambit] %leave ~)
    =.  level  new
    =.  cor  hand:sweep:listen-games:unmind
    (code eyre-id 204)
  ::
      [%api %body ~]
    =/  to    (str (get body 'how'))
    =/  roam  (num (get body 'roam'))
    ?.  &(?=(how to) (gte roam 1) (lte roam 20))  (code eyre-id 400)
    =.  figure
      %=  figure
        on     =([%b &] (get body 'on'))
        where  (end [3 100] (str (get body 'where')))
        how    to
        roam   roam
        pin    0
        who    (slaw %p (str (get body 'who')))
      ==
    (code eyre-id 204)
  ::
      [%api %body %here ~]   (body-here eyre-id body)
      [%api %body %heard ~]  =.  cor  (body-heard body)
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
    =.  chats   (~(del by chats) (str (get body 'in')))
    =.  recent  (~(del by recent) (str (get body 'in')))
    (code eyre-id 204)
  ::
      [%api %job @ ~]
    =/  id  (rush i.t.t.site dem)
    ?~  id  (code eyre-id 400)
    =/  old  (skim jobs |=(j=job =(id.j u.id)))
    =?  cor  ?=(^ old)  (eyes i.old ~)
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
      [%api %plan @ ~]
    =/  id=(unit @ud)  ?:(=('new' i.t.t.site) `next (rush i.t.t.site dem))
    ?~  id  (code eyre-id 400)
    ?.  put
      =.  plans  (~(del by plans) u.id)
      =.  cor    set-alarm
      (code eyre-id 204)
    =/  who  (slaw %p (str (get body 'ship')))
    ?~  who  (code eyre-id 400)
    ?.  (~(has in allow) u.who)  (code eyre-id 400)
    =/  new  (read-plan u.who body)
    ?~  new  (code eyre-id 400)
    ?.  |(=(u.id next) (~(has by plans) u.id))  (code eyre-id 404)
    =?  next  =(u.id next)  +(next)
    =.  plans  (~(put by plans) u.id u.new)
    =.  cor    set-alarm
    (code eyre-id 204)
  ::
      [%api %fact @ ~]
    =/  id=(unit @ud)  ?:(=('new' i.t.t.site) `next (rush i.t.t.site dem))
    ?~  id  (code eyre-id 400)
    ?.  put
      =.  facts  (~(del by facts) u.id)
      (code eyre-id 204)
    =/  text  (trim-text (str (get body 'text')))
    ?:  |(=('' text) (gth (met 3 text) 500))  (code eyre-id 400)
    ?.  |(=(u.id next) (~(has by facts) u.id))  (code eyre-id 404)
    =?  next  =(u.id next)  +(next)
    =.  facts  (~(put by facts) u.id [(str (get body 'in')) text])
    (code eyre-id 204)
  ::
      [%api %alerts @ ~]
    =/  who  (slaw %p i.t.t.site)
    ?:  |(?=(~ who) !put)
      =.  alert  ~
      =.  lost   |
      (code eyre-id 204)
    ?.  (~(has in allow) u.who)  (code eyre-id 400)
    =.  alert  who
    =?  cor  online  back
    =.  cor
      %-  warn
      ?:  =(~ wrong)  'I\'ll tell you here when something goes wrong. All is well now.'
      (join-lines ~['I\'ll tell you here when something goes wrong. Right now:'] ~(val by wrong))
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
      !=('stop' name)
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
      noltbook+b+&((tlon-up %noltbook) (~(has by wex.bowl) [/noltbook our.bowl %noltbook]))
      names+note-names
      body+figure-json
      :-  'games'
      ?.  gambit-up  ~
      (pairs ~[level+s+level able+b+(lien kits |=([n=@t @t] =('Games' n))) now+(numb ~(wyt by playing))])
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
      %+  turn  (skip kits |=([n=@t @t] =('Games' n)))
      |=  [name=@t about=@t]
      (pairs ~[name+s+name about+s+about reach+s+(~(gut by tools) name %off)])
      :-  'plans'
      a+(turn (sort ~(tap by plans) |=([a=[@ =plan] b=[@ =plan]] (lth next.plan.a next.plan.b))) plan-json)
      :-  'facts'
      :-  %a
      %+  turn  (sort ~(tap by facts) |=([a=[n=@ *] b=[n=@ *]] (lth n.a n.b)))
      |=  [n=@ud =fact]
      (pairs ~[id+(numb n) in+s+in.fact text+s+text.fact])
      watch+b+watch
      alert+?~(alert ~ (ship-json u.alert))
      wrong+a+(turn ~(val by wrong) |=(u=@t s+u))
      :-  'skills'
      :-  %a
      %+  turn  (sort ~(tap by skills) aor)
      |=  [name=@t =skill]
      (pairs ~[name+s+name when+s+when.skill text+s+text.skill reach+s+reach.skill])
  ==
::
::  +note-names: what the page calls the notes it lists
::
++  note-names
  ^-  json
  =/  halls=(list [@t json])  (turn spots.figure |=([id=@t name=@t] [(cat 3 'room/' id) s+name]))
  =/  ins=(set @t)
    %-  sy
    %+  skim  :(weld ~(tap in ~(key by chats)) (turn log |=(e=entry in.e)) (turn jobs |=(j=job in.j)))
    |=(in=@t =('note/' (end [3 5] in)))
  ?:  |(=(~ ins) !(tlon-up %noltbook))  (pairs:enjs:format halls)
  =/  kinds  (~(gas by *(map @t @t)) .^((list [@t @t]) %gx (weld nolt /note-ids/noun)))
  %-  pairs:enjs:format
  %+  weld  halls
  ^-  (list [@t json])
  %+  murn  ~(tap in ins)
  |=  in=@t
  =/  nid  (rsh [3 5] in)
  ?.  (~(has by kinds) nid)  ~
  `[in (get .^(json %gx (weld nolt /api/notes/[nid]/meta/json)) 'name')]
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
::  +story-pics: the pictures of a tlon story
::
++  story-pics
  |=  =json
  ^-  (list @t)
  %+  scag  3
  ^-  (list @t)
  |-  ^-  (list @t)
  ?+    json  ~
      [%a *]  (zing (turn p.json |=(=^json ^$(json json))))
      [%o *]
    =/  src  (str (get (get json 'image') 'src'))
    ?:  &(!=('' src) (lte (met 3 src) 2.000))  ~[src]
    (zing (turn ~(val by p.json) |=(=^json ^$(json json))))
  ==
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
