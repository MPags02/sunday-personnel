import Foundation

typealias StartingTrial = (score: Double, position: Position, offer: MarketOffer, starterUpgrade: Bool)

extension Career {
    func outsidePracticeJob(in bids: [StartingTrial], for club: GameClub, market m: LeagueMarket, pool: [Int:Athlete]) -> (MarketOffer,Double)? {
        guard m.phase == .freeAgency,m.round==1,let board=draft else{return nil}
        let held = bids.first{$0.position != .qb && $0.starterUpgrade}
        var protected=m,local=club
        if let held, let p=pool[held.offer.playerID] {
            protected.contracts[p.id]=held.offer.deal
            local.players.append(p)
        }
        let room=signingRoom(protected,club:local,signing:.qb)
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
        var winner:(MarketOffer,Double)?
        for (p,cash) in comparisons {
            guard let read=conditions.rosterProjection(for:p.id) else{continue}
            let gain=read.turnoverAdjustedPracticeYards-alternative
            guard gain>=1 else{continue}
            let priority=gain/(1+Double(cash.current)/Double(room))
            if winner == nil || priority>winner!.1 {
                winner=(MarketOffer(playerID:p.id,clubID:club.id,deal:cash,negotiationNote:"Staff projects a better passing offense with him competing to start."),priority)
            }
        }
        return winner
    }
}
