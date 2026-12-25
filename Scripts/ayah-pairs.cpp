// Read one row of integer spelling IDs per ayah. Emit the strict lower triangle.
// Independently check the bit-vector LCS against increasing matching positions.
#include <algorithm>
#include <iostream>
#include <sstream>
#include <vector>
using namespace std;
using Bits = unsigned __int128;
int main() {
    vector<vector<int>> rows;
    int size = 0;
    for (string line; getline(cin,line); ) {
        istringstream in(line);
        rows.emplace_back();
        for (int w; in >> w;) {
            if (w < 0 || w >= 77431) return 1;
            rows.back().push_back(w);
            size = max(size,w+1);
        }
        if (rows.back().empty() || rows.back().size()>128) return 2;
    }
    if (rows.size()!=6214) return 3;
    vector<Bits> masks(size);
    vector<vector<int>> positions(size);
    for (int i=0; i<int(rows.size()); ++i) {
        const auto &a=rows[i];
        for (int k=int(a.size())-1; k>=0; --k) {
            masks[a[k]] |= Bits(1)<<k;
            positions[a[k]].push_back(k);
        }
        for (int j=0; j<i; ++j) {
            Bits s=0;
            int tails[128], n=0;
            for (int w: rows[j]) {
                Bits x=s|masks[w];
                s=x & ~(x-((s<<1)|1));
                // Descending order prevents reusing a word from the second row.
                for (int pos: positions[w]) {
                    int *p=lower_bound(tails,tails+n,pos);
                    if (p==tails+n) ++n;
                    *p=pos;
                }
            }
            if (n!=__builtin_popcountll(s)+__builtin_popcountll(s>>64)) return 4;
            cout.put(char(n));
        }
        for (int w: a) { masks[w]=0; positions[w].clear(); }
    }
    return cout.flush() ? 0 : 5;
}
