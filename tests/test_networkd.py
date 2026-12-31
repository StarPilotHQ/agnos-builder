import importlib.util
from pathlib import Path

import pytest

SOURCE = Path(__file__).parents[1] / 'userspace/root/usr/comma/networkd.py'
HOTSPOT_NAT = ('iptables', '-t', 'nat', '-A', 'POSTROUTING')


@pytest.fixture
def nd(tmp_path, monkeypatch):
  spec = importlib.util.spec_from_file_location('agnos_networkd', SOURCE)
  module = importlib.util.module_from_spec(spec)
  spec.loader.exec_module(module)
  module.ran = []
  monkeypatch.setattr(module, 'run', lambda *cmd, may_fail=False: module.ran.append(cmd) or True)
  monkeypatch.setattr(module.subprocess, 'Popen', lambda *args, **kwargs: FakeDnsmasq())
  monkeypatch.setattr(module, 'RUN', tmp_path)
  for name in ('RESOLV_CONF', 'CELLULAR_DNS', 'IP_FORWARD'):
    monkeypatch.setattr(module, name, tmp_path / name)
  module.CELLULAR_DNS.write_text('10.0.0.1\n10.0.0.2')
  return module


class FakeDnsmasq:
  def kill(self):
    pass

  def wait(self):
    pass


def servers(nd):
  return [line.split()[1] for line in nd.RESOLV_CONF.read_text().splitlines() if line.startswith('nameserver')]


def test_cellular_name_servers_come_first_only_when_its_route_does(nd):
  nd.write_resolv_conf()
  assert servers(nd) == ['10.0.0.1', '10.0.0.2']
  nd.set_dns('wlan0', ['192.168.1.1'])
  assert servers(nd) == ['192.168.1.1']
  nd.set_dns('wlan0', ['192.168.1.1'], after_cellular=True)
  assert servers(nd) == ['10.0.0.1', '10.0.0.2', '192.168.1.1']
  nd.CELLULAR_DNS.unlink()
  nd.write_resolv_conf()
  assert servers(nd) == ['192.168.1.1']


def test_the_phone_tunnels_name_server_comes_first_while_it_exists(nd, tmp_path, monkeypatch):
  monkeypatch.setattr(nd, 'UPLINK_DNS', tmp_path / 'uplink.dns')
  nd.UPLINK_DNS.write_text('198.18.0.2\n')
  nd.set_dns('wlan0', ['192.168.1.1'])
  assert servers(nd) == ['192.168.1.1']
  monkeypatch.setattr(nd, 'UPLINK', 'lo')
  nd.write_resolv_conf()
  assert servers(nd) == ['198.18.0.2', '192.168.1.1']
  nd.UPLINK_DNS.unlink()
  nd.write_resolv_conf()
  assert servers(nd) == ['192.168.1.1']


def test_the_hotspot_brings_its_own_firewall_rules(nd):
  assert nd.start_hotspot(True) is not None and nd.IP_FORWARD.read_text() == '1'
  added = [cmd for cmd in nd.ran if cmd[0] == 'iptables' and cmd[3] == '-A']
  assert len(added) == len(nd.HOTSPOT_RULES) and added[0][:5] == HOTSPOT_NAT
  nd.ran.clear()
  nd.stop_hotspot()
  assert nd.IP_FORWARD.read_text() == '0' and len([cmd for cmd in nd.ran if cmd[:1] == ('iptables',) and cmd[3] == '-D']) == len(added)


def test_no_hotspot_without_its_rules(nd, monkeypatch):
  monkeypatch.setattr(nd, 'run', lambda *cmd, may_fail=False: cmd[0] != 'iptables')
  assert nd.start_hotspot(True) is None and nd.IP_FORWARD.read_text() == '0'


def test_changing_networks_only_stops_forwarding_for_the_hotspot(nd):
  daemon = object.__new__(nd.Networkd)
  daemon.leases, daemon.dnsmasq, daemon.pan_iface = {}, None, ''
  nd.IP_FORWARD.write_text('1')
  daemon.drop('wlan0')
  assert nd.IP_FORWARD.read_text() == '1'
  daemon.dnsmasq = FakeDnsmasq()
  daemon.drop('wlan0')
  assert nd.IP_FORWARD.read_text() == '0' and daemon.dnsmasq is None


def test_a_lease_that_cannot_be_applied_is_not_kept(nd, monkeypatch):
  dhcp = object.__new__(nd.Dhcp)
  dhcp.iface, dhcp.metric, dhcp.local, dhcp.bound, dhcp.net = 'wlan0', '600', False, '', ''
  monkeypatch.setattr(nd, 'run', lambda *cmd, may_fail=False: cmd[:3] != ('ip', 'route', 'replace'))
  options = {1: bytes([255, 255, 255, 0]), 3: bytes([192, 168, 1, 1])}
  assert not dhcp.apply('192.168.1.5', options) and dhcp.bound == ''
  monkeypatch.setattr(nd, 'run', lambda *cmd, may_fail=False: True)
  assert dhcp.apply('192.168.1.5', options) and dhcp.bound == '192.168.1.5'


def test_a_bluetooth_hotspots_name_servers_only_count_while_it_is_preferred(nd):
  nd.set_dns('bnep0', ['172.20.10.1'], after_cellular=True)
  assert servers(nd) == ['10.0.0.1', '10.0.0.2']
  nd.set_dns('wlan0', ['192.168.1.1'])
  assert servers(nd) == ['192.168.1.1']
  nd.set_dns('bnep0', ['172.20.10.1'])
  assert servers(nd) == ['172.20.10.1']
  nd.flush('bnep0')
  assert servers(nd) == ['192.168.1.1']


def test_a_bluetooth_hotspot_belongs_to_the_client_that_asked(nd):
  daemon = object.__new__(nd.Networkd)
  daemon.leases, daemon.dnsmasq, daemon.car = {}, None, None
  daemon.pan_client, daemon.pan_iface, daemon.pan_metric = None, '', nd.PAN_STANDBY_METRIC
  owner, other = object(), object()
  daemon.do_pan(owner, 'bnep0', False)
  daemon.do_pan(other, 'bnep1', True)
  assert (daemon.pan_client, daemon.pan_iface, daemon.pan_metric) == (owner, 'bnep0', nd.PAN_STANDBY_METRIC)
  daemon.do_pan(owner, 'bnep0', True)
  assert daemon.pan_metric == nd.PAN_ACTIVE_METRIC
  with pytest.raises(ValueError):
    daemon.do_pan(owner, 'wlan0', True)
  daemon.do_pan(owner, '', False)
  assert (daemon.pan_client, daemon.pan_iface) == (None, '') and ('ip', '-4', 'route', 'flush', 'dev', 'bnep0') in nd.ran
