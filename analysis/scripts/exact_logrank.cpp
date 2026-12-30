// [[Rcpp::plugins(cpp17)]]
#include <Rcpp.h>
#include <algorithm>
#include <cmath>
#include <vector>
using namespace Rcpp;

// U_d = sum over events of (event in control) - nC / (nC + nT).
// Large U favors treatment. The state after d events is (control
// events a, U). U is held on a lattice of width h. Each step shifts a
// whole row, so rounding every shift up (mode 1) or down (mode -1)
// moves U by less than h per event in a known direction. Crossing
// probabilities are monotone in U, which makes modes 1 and -1 bounds.
struct Row {
  long lo = 0;
  std::vector<double> p;
};

static long shift_of(double x, double h, int mode) {
  double v = x / h;
  if (mode > 0) return (long)std::ceil(v - 1e-9);
  if (mode < 0) return (long)std::floor(v + 1e-9);
  return std::lround(v);
}

static void add_row(Row &to, const Row &from, long s, double w) {
  if (from.p.empty() || w <= 0) return;
  long lo = from.lo + s, hi = lo + (long)from.p.size();
  if (to.p.empty()) {
    to.lo = lo;
    to.p.assign(from.p.size(), 0.0);
  } else {
    if (lo < to.lo) {
      to.p.insert(to.p.begin(), to.lo - lo, 0.0);
      to.lo = lo;
    }
    if (hi > to.lo + (long)to.p.size()) to.p.resize(hi - to.lo, 0.0);
  }
  double *q = to.p.data() + (lo - to.lo);
  for (size_t i = 0; i < from.p.size(); ++i) q[i] += w * from.p[i];
}

static void trim(Row &r) {
  size_t i = 0, j = r.p.size();
  while (i < j && r.p[i] == 0.0) ++i;
  while (j > i && r.p[j - 1] == 0.0) --j;
  if (i > 0 || j < r.p.size()) {
    r.p = std::vector<double>(r.p.begin() + i, r.p.begin() + j);
    r.lo += (long)i;
  }
}

// eff / fut: boundaries on U (reject if U >= eff, stop for futility if
// U <= fut). When spend_eff or spend_fut is true the boundary is found
// here from the cumulative spending vector under hazard ratio hr.
// [[Rcpp::export]]
List lr_recursion(int n_c, int n_t, int d_max, double hr,
                  NumericVector eff, NumericVector fut,
                  bool spend_eff, NumericVector alpha_cum,
                  bool spend_fut, NumericVector beta_cum,
                  LogicalVector look, double h, int mode) {
  std::vector<Row> f(1), g;
  f[0].p.assign(1, 1.0);
  NumericVector e_out(d_max, R_PosInf), f_out(d_max, R_NegInf);
  NumericVector p_eff(d_max), p_fut(d_max);
  double used_e = 0, used_f = 0, cells = 0;
  for (int d = 1; d <= d_max; ++d) {
    g.assign(d + 1, Row());
    for (int a = 0; a < (int)f.size(); ++a) {
      if (f[a].p.empty()) continue;
      double rc = n_c - a, rt = n_t - (d - 1 - a);
      if (rc < 0 || rt < 0 || rc + rt <= 0) continue;
      double e = rc / (rc + rt), pc = rc / (rc + hr * rt);
      add_row(g[a + 1], f[a], shift_of(1 - e, h, mode), pc);
      add_row(g[a], f[a], shift_of(-e, h, mode), 1 - pc);
      cells += 2.0 * f[a].p.size();
    }
    int i = d - 1;
    if (look[i]) {
      long lo = 0, hi = 0;
      bool first = true;
      for (auto &r : g) if (!r.p.empty()) {
        long b = r.lo + (long)r.p.size() - 1;
        if (first || r.lo < lo) lo = r.lo;
        if (first || b > hi) hi = b;
        first = false;
      }
      std::vector<double> m;
      if (spend_eff || spend_fut) {
        m.assign(hi - lo + 1, 0.0);
        for (auto &r : g)
          for (size_t j = 0; j < r.p.size(); ++j) m[r.lo - lo + j] += r.p[j];
      }
      long ce, cf;
      if (spend_eff) {
        double room = alpha_cum[i] - used_e, s = 0;
        long k = hi;
        while (k >= lo && s + m[k - lo] <= room) s += m[k-- - lo];
        ce = k + 1;
      } else {
        double v = eff[i] / h;
        ce = v > hi + 1 ? hi + 1 : v < lo ? lo : (long)std::ceil(v - 1e-7);
      }
      if (spend_fut) {
        double room = beta_cum[i] - used_f, s = 0;
        long k = lo;
        while (k < ce && k <= hi && s + m[k - lo] <= room) s += m[k++ - lo];
        cf = k - 1;
      } else {
        double v = fut[i] / h;
        cf = v < lo - 1 ? lo - 1 : v > hi ? hi : (long)std::floor(v + 1e-7);
      }
      if (cf >= ce) cf = ce - 1;
      if (ce <= hi) e_out[i] = ce * h;
      if (cf >= lo) f_out[i] = cf * h;
      double pe = 0, pf = 0;
      for (auto &r : g)
        for (size_t j = 0; j < r.p.size(); ++j) {
          long k = r.lo + (long)j;
          if (k >= ce) { pe += r.p[j]; r.p[j] = 0; }
          else if (k <= cf) { pf += r.p[j]; r.p[j] = 0; }
        }
      p_eff[i] = pe; p_fut[i] = pf;
      used_e += pe; used_f += pf;
      for (auto &r : g) trim(r);
    }
    f.swap(g);
  }
  double left = 0;
  for (auto &r : f) for (double x : r.p) left += x;
  return List::create(_["eff"] = e_out, _["fut"] = f_out,
                      _["p_eff"] = p_eff, _["p_fut"] = p_fut,
                      _["p_end"] = left, _["cells"] = cells);
}

// Complete enumeration of all 2^d_max arm sequences, for checking.
// [[Rcpp::export]]
NumericVector lr_enumerate(int n_c, int n_t, int d_max, double hr,
                           NumericVector eff, NumericVector fut) {
  NumericVector out(2 * d_max);
  for (long s = 0; s < (1L << d_max); ++s) {
    double p = 1, u = 0;
    int a = 0;
    for (int d = 1; d <= d_max && p > 0; ++d) {
      double rc = n_c - a, rt = n_t - (d - 1 - a);
      double e = rc / (rc + rt), pc = rc / (rc + hr * rt);
      bool x = (s >> (d - 1)) & 1;
      p *= x ? pc : 1 - pc;
      u += (x ? 1 : 0) - e;
      a += x;
      bool up = u >= eff[d - 1] - 1e-9, dn = u <= fut[d - 1] + 1e-9;
      if (up || dn) {
        // Count each stopped prefix once: later bits must be zero.
        if ((s >> d) == 0) out[(up ? 0 : d_max) + d - 1] += p;
        break;
      }
    }
  }
  return out;
}

// Brownian recursion for the usual large-sample spending boundary, on
// the scale of U with variance v per event.
// [[Rcpp::export]]
NumericVector normal_spending(int d_max, double v, NumericVector alpha_cum,
                              LogicalVector look, double h) {
  int half = (int)std::ceil(9 * std::sqrt(d_max * v) / h);
  int n = 2 * half + 1, w = (int)std::ceil(9 * std::sqrt(v) / h);
  std::vector<double> k(2 * w + 1), f(n, 0.0), g(n);
  double tot = 0;
  for (int j = -w; j <= w; ++j) tot += k[j + w] = std::exp(-j * h * j * h / (2 * v));
  for (double &x : k) x /= tot;
  f[half] = 1;
  NumericVector out(d_max, R_PosInf);
  double used = 0;
  for (int d = 0; d < d_max; ++d) {
    std::fill(g.begin(), g.end(), 0.0);
    for (int i = 0; i < n; ++i) if (f[i] > 1e-300)
      for (int j = std::max(-w, -i); j <= std::min(w, n - 1 - i); ++j)
        g[i + j] += f[i] * k[j + w];
    if (look[d]) {
      double room = alpha_cum[d] - used, s = 0;
      int i = n - 1;
      while (i >= 0 && s + g[i] <= room) s += g[i--];
      double part = g[i] > 0 ? (room - s) / g[i] : 0;
      out[d] = (i - half + 0.5 - part) * h;
      for (int j = i + 1; j < n; ++j) g[j] = 0;
      g[i] *= 1 - part;
      used = alpha_cum[d];
    }
    f.swap(g);
  }
  return out;
}

static double cox_log_hr(const std::vector<int> &x, const std::vector<double> &rc,
                         const std::vector<double> &rt, int d) {
  double b = 0;
  for (int it = 0; it < 30; ++it) {
    double u = 0, i2 = 0;
    for (int j = 0; j < d; ++j) {
      double p = std::exp(b) * rt[j] / (std::exp(b) * rt[j] + rc[j]);
      u += (1 - x[j]) - p; i2 += p * (1 - p);
    }
    if (i2 < 1e-8) break;
    double s = std::max(-1.0, std::min(1.0, u / i2));
    b += s;
    if (std::fabs(b) > 6 || std::fabs(s) < 1e-8) break;
  }
  return std::max(-6.0, std::min(6.0, b));
}

// Simulated event sequences with all patients at risk from time zero.
// Rules are columns of eff and fut. If prior_sd > 0, one more rule uses
// the posterior from the Cox partial likelihood, with threshold gamma
// and the futility boundary in cox_fut. Columns returned per rule:
// reject, events at stopping, estimated log hazard ratio at stopping.
// [[Rcpp::export]]
NumericMatrix lr_simulate(int n_rep, int n_c, int n_t, int d_max, double hr,
                          NumericMatrix eff, NumericMatrix fut,
                          double prior_sd, double gamma,
                          NumericVector cox_fut) {
  int nr = eff.ncol(), nx = nr + (prior_sd > 0 ? 1 : 0), G = 401;
  NumericMatrix out(n_rep, 3 * nx);
  std::vector<double> b(G), pr(G), ll(G), rc(d_max), rt(d_max);
  std::vector<int> x(d_max);
  // An even split of nodes around zero gives the prior mass 1/2 below 0.
  double wd = std::min(6 * prior_sd, 6.0);
  for (int j = 0; j < G; ++j) {
    b[j] = -wd + 2 * wd * j / (G - 1);
    pr[j] = prior_sd > 0 ? -b[j] * b[j] / (2 * prior_sd * prior_sd) : 0;
  }
  for (int r = 0; r < n_rep; ++r) {
    int a = 0, open = nx;
    double u = 0;
    std::vector<char> done(nx, 0);
    ll = pr;
    for (int d = 1; d <= d_max && open; ++d) {
      double c = n_c - a, t = n_t - (d - 1 - a);
      x[d - 1] = R::unif_rand() < c / (c + hr * t);
      rc[d - 1] = c; rt[d - 1] = t;
      u += x[d - 1] - c / (c + t);
      a += x[d - 1];
      double post = 0;
      if (nx > nr && !done[nr]) {
        double mx = -1e300, s0 = 0, s1 = 0;
        for (int j = 0; j < G; ++j) {
          ll[j] += (x[d - 1] ? 0 : b[j]) - std::log(std::exp(b[j]) * t + c);
          mx = std::max(mx, ll[j]);
        }
        for (int j = 0; j < G; ++j) {
          double w = std::exp(ll[j] - mx);
          s0 += w;
          s1 += j < G / 2 ? w : j == G / 2 ? w / 2 : 0;
        }
        post = s1 / s0;
      }
      for (int k = 0; k < nx; ++k) if (!done[k]) {
        bool up = k < nr ? u >= eff(d - 1, k) - 1e-9 : post >= gamma;
        bool dn = u <= (k < nr ? fut(d - 1, k) : cox_fut[d - 1]) + 1e-9;
        if (up || dn || d == d_max) {
          done[k] = 1; --open;
          out(r, 3 * k) = up;
          out(r, 3 * k + 1) = d;
          out(r, 3 * k + 2) = cox_log_hr(x, rc, rt, d);
        }
      }
    }
  }
  return out;
}

// Staggered entry: uniform accrual over `accrual`, Weibull event times
// from entry. The logrank score is recomputed in patient time at every
// event, in calendar order, and compared with fixed boundaries.
// [[Rcpp::export]]
NumericMatrix lr_staggered(int n_rep, int n_c, int n_t, int d_max, double hr,
                           NumericMatrix eff, NumericMatrix fut,
                           double accrual, double shape) {
  int n = n_c + n_t, nr = eff.ncol();
  NumericMatrix out(n_rep, 2 * nr);
  std::vector<double> en(n), ti(n);
  std::vector<int> byt(n), byc(n);
  for (int r = 0; r < n_rep; ++r) {
    for (int i = 0; i < n; ++i) {
      double rate = i < n_c ? 1 : hr;
      en[i] = accrual * R::unif_rand();
      ti[i] = std::pow(R::exp_rand() / rate, 1 / shape);
      byt[i] = byc[i] = i;
    }
    std::sort(byt.begin(), byt.end(), [&](int p, int q) { return ti[p] < ti[q]; });
    std::sort(byc.begin(), byc.end(),
              [&](int p, int q) { return en[p] + ti[p] < en[q] + ti[q]; });
    std::vector<char> done(nr, 0);
    int open = nr;
    std::vector<double> fu(n);
    std::vector<int> ord(n);
    for (int d = 1; d <= d_max && open; ++d) {
      double now = en[byc[d - 1]] + ti[byc[d - 1]];
      double u = 0;
      int c = 0, t = 0;
      // Follow-up at `now`, walked from longest to shortest.
      for (int i = 0; i < n; ++i) fu[i] = std::min(ti[i], now - en[i]);
      ord.clear();
      for (int i = 0; i < n; ++i) if (fu[i] > 0) ord.push_back(i);
      std::sort(ord.begin(), ord.end(), [&](int p, int q) { return fu[p] > fu[q]; });
      for (int i : ord) {
        (i < n_c ? c : t) += 1;
        if (en[i] + ti[i] <= now + 1e-12) u += (i < n_c) - (double)c / (c + t);
      }
      for (int k = 0; k < nr; ++k) if (!done[k]) {
        bool up = u >= eff(d - 1, k) - 1e-9, dn = u <= fut(d - 1, k) + 1e-9;
        if (up || dn || d == d_max) {
          done[k] = 1; --open;
          out(r, 2 * k) = up; out(r, 2 * k + 1) = d;
        }
      }
    }
  }
  return out;
}
