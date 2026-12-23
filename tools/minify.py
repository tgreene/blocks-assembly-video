# strip comments and whitespace from the Metal source (macros and #includes keep their own line)
import re, sys
s = re.sub(r'//[^\n]*', '', open(sys.argv[1]).read()); out = ''
for l in s.split('\n'):
    l = re.sub(r'\s+', ' ', l.strip())
    if not l: continue
    if l[0] == '#':
        out = out.rstrip('\n') + '\n' + l + '\n'; continue
    out += re.sub(r' ?([-+*/=<>?:;,{}()\[\]&|!%^~]) ?', r'\1', l) + ('' if l[-1] in ';,{}()=+-*/?:|&' else ' ')
out = re.sub(r'(?<![\w.])0+\.(\d)', r'.\1', out)
assert out.isascii(); open(sys.argv[2], 'w').write(out.strip())
