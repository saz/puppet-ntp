# frozen_string_literal: true

require 'spec_helper_acceptance'

def ntp_platform
  case fact('os.family')
  when 'Debian'
    {
      package: 'ntpsec',
      config_file: '/etc/ntpsec/ntp.conf',
      service_name: 'ntpsec',
      driftfile: '/var/lib/ntpsec/ntp.drift',
    }
  when 'RedHat'
    {
      package: 'ntp',
      config_file: '/etc/ntp.conf',
      service_name: 'ntpd',
      driftfile: '/var/lib/ntp/drift',
    }
  when 'Suse'
    {
      package: 'ntp',
      config_file: '/etc/ntp.conf',
      service_name: 'ntpd',
      driftfile: '/var/lib/ntp/drift/ntp.drift',
    }
  when 'Archlinux', 'Gentoo'
    {
      package: 'ntp',
      config_file: '/etc/ntp.conf',
      service_name: 'ntpd',
      driftfile: '/var/lib/ntp/ntp.drift',
    }
  else
    raise "Unsupported OS family: #{fact('os.family')}"
  end
end

describe 'ntp class' do
  let(:platform) { ntp_platform }

  context 'with default parameters' do
    let(:pp) do
      <<~PUPPET
        class { 'ntp': }
      PUPPET
    end

    it 'applies idempotently with no errors' do
      apply_manifest(pp, catch_failures: true)
      apply_manifest(pp, catch_changes: true)
    end

    describe package(ntp_platform[:package]) do
      it { is_expected.to be_installed }
    end

    describe file(ntp_platform[:config_file]) do
      it { is_expected.to be_file }
      it { is_expected.to be_owned_by 'root' }
      it { is_expected.to be_grouped_into 'root' }
      it { is_expected.to be_mode '644' }
      its(:content) { is_expected.to include('# file is managed by puppet') }
      its(:content) { is_expected.to match(%r{^driftfile #{Regexp.escape(platform[:driftfile])}$}) }
      its(:content) { is_expected.to match(%r{^server 0\.pool\.ntp\.org$}) }
      its(:content) { is_expected.to match(%r{^server 1\.pool\.ntp\.org$}) }
      its(:content) { is_expected.to match(%r{^server 2\.pool\.ntp\.org$}) }
      its(:content) { is_expected.to match(%r{^server 3\.pool\.ntp\.org$}) }
      its(:content) { is_expected.to match(%r{^restrict -4 default nomodify nopeer noquery notrap$}) }
      its(:content) { is_expected.to match(%r{^restrict 127\.0\.0\.1$}) }
      its(:content) { is_expected.to match(%r{^restrict ::1$}) }
    end

    describe service(ntp_platform[:service_name]) do
      it { is_expected.to be_enabled }
      it { is_expected.to be_running }
    end
  end

  context 'with custom servers and pools' do
    let(:pp) do
      <<~PUPPET
        class { 'ntp':
          server_list    => ['a.example.com', 'b.example.com iburst'],
          server_options => 'minpoll 4',
          pool_list      => ['pool.example.com'],
          pool_options   => 'maxpoll 10',
        }
      PUPPET
    end

    it 'applies idempotently with no errors' do
      apply_manifest(pp, catch_failures: true)
      apply_manifest(pp, catch_changes: true)
    end

    describe file(ntp_platform[:config_file]) do
      its(:content) { is_expected.to match(%r{^server a\.example\.com minpoll 4$}) }
      its(:content) { is_expected.to match(%r{^server b\.example\.com iburst minpoll 4$}) }
      its(:content) { is_expected.to match(%r{^pool pool\.example\.com maxpoll 10$}) }
      its(:content) { is_expected.not_to match(%r{^server 0\.pool\.ntp\.org}) }
    end
  end

  context 'with server mode enabled' do
    let(:pp) do
      <<~PUPPET
        class { 'ntp':
          server_enabled   => true,
          query_networks   => ['192.168.0.0/255.255.255.0', '172.16.0.0/255.255.0.0'],
          interface_ignore => ['all'],
          interface_listen => ['lo'],
          tinker_panic     => true,
          disable_monitor  => true,
        }
      PUPPET
    end

    it 'applies idempotently with no errors' do
      apply_manifest(pp, catch_failures: true)
      apply_manifest(pp, catch_changes: true)
    end

    describe file(ntp_platform[:config_file]) do
      its(:content) { is_expected.to match(%r{^tinker panic 0$}) }
      its(:content) { is_expected.to match(%r{^disable monitor$}) }
      its(:content) { is_expected.to match(%r{^interface ignore all$}) }
      its(:content) { is_expected.to match(%r{^interface listen lo$}) }
      its(:content) { is_expected.to match(%r{^restrict -4 default kod notrap nomodify nopeer noquery$}) }
      its(:content) { is_expected.to match(%r{^restrict -6 default kod notrap nomodify nopeer noquery$}) }
      its(:content) { is_expected.to match(%r{^restrict 192\.168\.0\.0 mask 255\.255\.255\.0$}) }
      its(:content) { is_expected.to match(%r{^restrict 172\.16\.0\.0 mask 255\.255\.0\.0$}) }
    end
  end

  context 'with statistics enabled' do
    let(:pp) do
      <<~PUPPET
        class { 'ntp':
          enable_statistics => true,
          statsdir          => '/var/log/ntpstats',
        }
      PUPPET
    end

    it 'applies idempotently with no errors' do
      apply_manifest(pp, catch_failures: true)
      apply_manifest(pp, catch_changes: true)
    end

    describe file(ntp_platform[:config_file]) do
      its(:content) { is_expected.to match(%r{^statsdir /var/log/ntpstats$}) }
      its(:content) { is_expected.to match(%r{^statistics loopstats peerstats clockstats$}) }
      its(:content) { is_expected.to match(%r{^filegen loopstats file loopstats type day enable$}) }
      its(:content) { is_expected.to match(%r{^filegen peerstats file peerstats type day enable$}) }
      its(:content) { is_expected.to match(%r{^filegen clockstats file clockstats type day enable$}) }
    end
  end

  context 'with statistics enabled but no statsdir' do
    let(:pp) do
      <<~PUPPET
        class { 'ntp':
          enable_statistics => true,
        }
      PUPPET
    end

    it 'fails with an error' do
      result = apply_manifest(pp, expect_failures: true)

      expect(result.output).to match(%r{statsdir parameter must be set, if enable_statistics is true})
    end
  end

  context 'with a custom defaults file' do
    let(:defaults_file) { '/tmp/ntp.defaults.acceptance' }

    let(:pp) do
      <<~PUPPET
        class { 'ntp':
          defaults_file      => '#{defaults_file}',
          defaults_file_tpl  => 'ntp.defaults.debian.erb',
          ntpd_start_options => '-g',
        }
      PUPPET
    end

    after(:all) do
      on(default, 'rm -f /tmp/ntp.defaults.acceptance')
    end

    it 'applies idempotently with no errors' do
      apply_manifest(pp, catch_failures: true)
      apply_manifest(pp, catch_changes: true)
    end

    describe file('/tmp/ntp.defaults.acceptance') do
      it { is_expected.to be_file }
      it { is_expected.to be_owned_by 'root' }
      it { is_expected.to be_grouped_into 'root' }
      it { is_expected.to be_mode '644' }
      its(:content) { is_expected.to include('# file is managed by puppet') }
      its(:content) { is_expected.to include('NTPD_OPTS="-g"') }
    end
  end

  context 'with the service stopped and disabled' do
    let(:pp) do
      <<~PUPPET
        class { 'ntp':
          service_ensure => 'stopped',
          service_enable => false,
        }
      PUPPET
    end

    it 'applies idempotently with no errors' do
      apply_manifest(pp, catch_failures: true)
      apply_manifest(pp, catch_changes: true)
    end

    describe service(ntp_platform[:service_name]) do
      it { is_expected.not_to be_enabled }
      it { is_expected.not_to be_running }
    end
  end

  context 'with ensure set to absent' do
    let(:pp) do
      <<~PUPPET
        class { 'ntp':
          ensure => 'absent',
        }
      PUPPET
    end

    it 'applies idempotently with no errors' do
      apply_manifest(pp, catch_failures: true)
      apply_manifest(pp, catch_changes: true)
    end

    describe package(ntp_platform[:package]) do
      it { is_expected.not_to be_installed }
    end

    describe file(ntp_platform[:config_file]) do
      it { is_expected.not_to exist }
    end
  end
end
