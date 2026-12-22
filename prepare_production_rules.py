"""Generate a candidate from an exact exported rules backup; never deploy."""
import argparse
from pathlib import Path
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('backup',type=Path)
parser.add_argument('candidate',type=Path)
a=parser.parse_args()
if a.backup.resolve()==a.candidate.resolve():
    raise SystemExit('Will not overwrite the backup.')
s=a.backup.read_text()
def inside_function(name,old,new):
    global s
    marker='function '+name+'('
    i=s.index(marker)
    j=s.find('\n    function ',i+len(marker))
    if j<0: j=len(s)
    section=s[i:j]
    if section.count(old)!=1: raise SystemExit('Unexpected rules format in '+name)
    s=s[:i]+section.replace(old,new,1)+s[j:]
inside_function('orderEditable',"&& data.get('deliveryStatus', '') != 'Delivered';","&& !(data.get('deliveryStatus', '') in ['Picked Up', 'Delivered'])\n        && data.get('autoBillState', '') != 'Scheduled';")
for name in ('validOrderEdit','validCancellation'):
    inside_function(name,'&& orderEditable(old)',"""&& orderEditable(old)
        && (isManager()
          || (old.status == 'Pending'
            && old.get('createdBy', '') == request.auth.uid))""")
inside_function('validAdminBilling',"&& old.get('deliveryStatus', '') != 'Delivered'","&& !(old.get('deliveryStatus', '') in ['Picked Up', 'Delivered'])\n        && old.get('autoBillState', '') != 'Scheduled'")
a.candidate.write_text(s)
print('Candidate saved. Review diff and run emulator tests before publishing.')
