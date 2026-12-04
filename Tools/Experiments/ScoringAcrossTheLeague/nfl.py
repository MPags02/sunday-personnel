"""Read complete NFL team totals for the completed regular seasons in this study."""
import json
from pathlib import Path
from html.parser import HTMLParser
from urllib.request import Request, urlopen
import sys

class Table(HTMLParser):
    def __init__(self):
        super().__init__()
        self.rows=[]
        self.row=None
        self.cell=None
    def handle_starttag(self,tag,attrs):
        if tag=='tr': self.row=[]
        if tag in {'td','th'} and self.row is not None: self.cell=[]
    def handle_data(self,data):
        if self.cell is not None:self.cell.append(data)
    def handle_endtag(self,tag):
        if tag in {'td','th'} and self.cell is not None:
            self.row.append(' '.join(' '.join(self.cell).split()))
            self.cell=None
        if tag=='tr' and self.row:
            self.rows.append(self.row)
            self.row=None

def get(url):
    parser=Table()
    request=Request(url,headers={'User-Agent':'Mozilla/5.0'})
    with urlopen(request,timeout=35) as response: parser.feed(response.read().decode())
    header,*rows=parser.rows
    assert len(rows)==32,(url,len(rows))
    return header,rows

def standings(year):
    url=f'https://www.nfl.com/standings/league/{year}/REG'
    head,rows=get(url)
    i=head.index('PF')
    total=sum(int(r[i]) for r in rows)
    assert total==sum(int(r[head.index('PA')]) for r in rows)
    games=sum(int(r[head.index(k)]) for r in rows for k in ('W','L','T'))
    return dict(year=year,teamGames=games,points=total,pointsPerTeamGame=round(total/games,4),
                lowestSeasonPoints=min(int(r[i]) for r in rows),highestSeasonPoints=max(int(r[i]) for r in rows),source=url)

def stats(path,fields):
    url='https://www.nfl.com/stats/team-stats/'+path+'/2024/reg/all'
    head,rows=get(url)
    total={k:sum(int(r[head.index(field)].replace(',','')) for r in rows) for k,field in fields.items()}
    return dict(source=url,counts=total)

if __name__=='__main__':
    data=dict(standings=[standings(y) for y in (2022,2023,2024,2025)])
    sources={'passing':('offense/passing',{'attempts':'Att','passTD':'TD','interceptions':'INT','sacks':'Sck'}),
             'rushing':('offense/rushing',{'carries':'Att','rushTD':'TD','yards':'Rush Yds'}),
             'kicking':('special-teams/field-goals',{'fg':'FGM','fgAttempts':'Att'}),
             'punting':('special-teams/punts',{'punts':'Punts'})}
    for name,(path,fields) in sources.items():
        data[name]=stats(path,fields)
    Path(sys.argv[1]).write_text(json.dumps(data,indent=2)+'\n',encoding='utf8')
