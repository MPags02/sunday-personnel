import Foundation

typealias StartingTrial = (score: Double, position: Position, offer: MarketOffer, starterUpgrade: Bool)

extension Career {
    func outsidePracticeJob(in bids: [StartingTrial], for club: GameClub, market m: LeagueMarket, pool: [Int:Athlete]) -> (MarketOffer,Double)? {
        guard m.phase == .freeAgency,m.round==1,let board=draft else{return nil}
        let room=signingRoom(m,club:club,signing:.qb)
        guard room>=750 else{return nil}
        let incumbents=club.depth(at:.qb)+(m.reserves?.injured[club.id] ?? []).filter{$0.position == .qb}
        let grade=incumbents.map{evaluation(of:$0,for:club.id).projectedGrade}.max() ?? 58
        var comparisons:[(Athlete,Deal)]=[]
        for b in bids where b.position == .qb && b.starterUpgrade {
            guard let p=pool[b.offer.playerID],p.weeksOut==0 else{continue}
            let v=evaluation(of:p,for:club.id)
            guard v.expectedRole>=0.6,v.projectedGrade>=grade+5 else{continue}
            if let deal=Evaluation.leastExpensiveTerms(upTo:min(room,v.estimate),terms:{try! Deal(annual:$0,years:1,guaranteed:$0,shape:.even)},accepted:{
                Evaluation.appeal(of:$0,to:p,club:club,value:v)>=m.acceptanceTarget(for:v)
            }) {comparisons.append((p,deal))}
        }
        guard !comparisons.isEmpty else{return nil}
        var practice=self
        practice.clubs[club.id].players.append(contentsOf:comparisons.map{$0.0})
        for i in incumbents where i.weeksOut>0{ var healed=i;healed.weeksOut=0;practice.clubs[club.id].players.removeAll{$0.id==i.id};practice.clubs[club.id].players.append(healed)}
        let conditions=practice.passingEnvironment(for:club.id)
        guard conditions.callCount>0 else{return nil}
        var alternative=incumbents.compactMap{conditions.rosterProjection(for:$0.id)?.turnoverAdjustedPracticeYards}.max()
        let picks=availablePicks(club.id).filter{$0.year==board.year && $0.round<=3}
        if let slot=picks.map({ p in (p.round-1)*32 + (board.finalFirstRoundSlots.flatMap{$0.indices.contains(p.original) ? $0[p.original] : nil} ?? upcomingDraftPriority.firstIndex(of:p.original).map{$0+1} ?? 32) }).min() {
            let qbs=board.board.filter{$0.athlete.position == .qb && $0.teamID==nil && ($0.publicRank ?? Int.max)>=slot && ($0.publicRank ?? Int.max)<slot+32}.sorted{($0.publicRank ?? Int.max)<($1.publicRank ?? Int.max)}
            if var recruit=qbs.first {
                recruit.visits=recruit.visits.filter{$0.observingClub==club.id}
                if let rookie=conditions.projection(for:recruit){alternative=max(alternative ?? rookie.turnoverAdjustedPracticeYards,rookie.turnoverAdjustedPracticeYards)}
            }
        }
        guard let alternative else{return nil}
        struct Job { let player:Athlete;let deal:Deal;let gain:Double }
        var other:[Job]=[],seen=Set<Position>()
        for b in bids where b.starterUpgrade && b.position != .qb {
            guard !seen.contains(b.position),let player=pool[b.offer.playerID] else{continue}
            let depth=club.depth(at:b.position)+(m.reserves?.injured[club.id] ?? []).filter{$0.position==b.position}
            let seats=b.position.startingJobs(in:club.plan)
            let values=depth.map{evaluation(of:$0,for:club.id)}.sorted{$0.projectedGrade>$1.projectedGrade}
            let previous=values.count<seats ? 750:values[seats-1].estimate
            let gain=Double(evaluation(of:player,for:club.id).estimate-previous)
            if gain>0{other.append(Job(player:player,deal:b.offer.deal,gain:gain));seen.insert(b.position)}
            if other.count==4 {break}
        }
        func funded(_ job: Job, from ledger:LeagueMarket, team:GameClub) -> Bool {
            guard let opening=try? signingOpening(in:ledger,club:team,for:job.player,releasing:nil) else{return false}
            return job.deal.fits(room:offerRoom(in:ledger,opening:opening,position:job.player.position,years:job.deal.years))
        }
        func nearTermAlternatives(_ index:Int,_ ledger:LeagueMarket,_ team:GameClub)->Double{
            guard index<other.count else{return 0}
            let job=other[index],skip=nearTermAlternatives(index+1,ledger,team)
            guard funded(job,from:ledger,team:team) else{return skip}
            var next=ledger,t=team;next.contracts[job.player.id]=job.deal;t.players.append(job.player)
            return max(skip,job.gain+nearTermAlternatives(index+1,next,t))
        }
        let incumbentPrice=incumbents.map{evaluation(of:$0,for:club.id)}.max{$0.projectedGrade<$1.projectedGrade}?.estimate ?? 750
        let readings=comparisons.compactMap{pair -> (Athlete,Deal,Double,Double)? in
            let (p,cash)=pair
            guard let read=conditions.rosterProjection(for:p.id) else{return nil}
            let gain=read.turnoverAdjustedPracticeYards-alternative
            guard gain>=1 else{return nil}
            let marginal=Double(max(0,evaluation(of:p,for:club.id).estimate-incumbentPrice))
            return (p,cash,gain,marginal)
        }
        guard let best=readings.max(by:{$0.2<$1.2}),best.3>0 else{return nil}
        let unfilled=nearTermAlternatives(0,m,club)
        var winner:(MarketOffer,Double)?
        for (p,cash,edge,_) in readings {
            var ledger=m,team=club;ledger.contracts[p.id]=cash;team.players.append(p)
            let next=nearTermAlternatives(0,ledger,team)
            let value=next-unfilled + best.3*edge/best.2
            guard value>0 else{continue}
            if winner==nil || value>winner!.1 {
                winner=(MarketOffer(playerID:p.id,clubID:club.id,deal:cash,negotiationNote:"Staff projects a better passing offense with him competing to start."),value)
            }
        }
        return winner
    }
}
