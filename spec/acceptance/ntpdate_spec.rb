# frozen_string_literal: true

require 'spec_helper_acceptance'

if fact('os.family') == 'RedHat'
  describe 'ntp::ntpdate class' do
    context 'with default parameters' do
      let(:pp) do
        <<~PUPPET
          class { 'ntp::ntpdate': }
        PUPPET
      end

      it 'applies idempotently with no errors' do
        apply_manifest(pp, catch_failures: true)
        apply_manifest(pp, catch_changes: true)
      end

      describe package('ntpdate') do
        it { is_expected.to be_installed }
      end

      describe file('/etc/ntp/step-tickers') do
        it { is_expected.to be_file }
        it { is_expected.to be_owned_by 'root' }
        it { is_expected.to be_grouped_into 'root' }
        it { is_expected.to be_mode '644' }
        its(:content) { is_expected.to include('# file is managed by puppet') }
        its(:content) { is_expected.to match(%r{0\.pool\.ntp\.org}) }
        its(:content) { is_expected.to match(%r{1\.pool\.ntp\.org}) }
        its(:content) { is_expected.to match(%r{2\.pool\.ntp\.org}) }
        its(:content) { is_expected.to match(%r{3\.pool\.ntp\.org}) }
      end

      describe file('/etc/sysconfig/ntpdate') do
        it { is_expected.to be_file }
        it { is_expected.to be_owned_by 'root' }
        it { is_expected.to be_grouped_into 'root' }
        it { is_expected.to be_mode '644' }
        its(:content) { is_expected.to include('# file is managed by puppet') }
        its(:content) { is_expected.to include('OPTIONS="-U ntp -s -b"') }
        its(:content) { is_expected.to include('SYNC_HWCLOCK=no') }
      end
    end

    context 'with custom parameters' do
      let(:pp) do
        <<~PUPPET
          class { 'ntp::ntpdate':
            server_list     => ['time1.example.com', 'time2.example.com'],
            ntpdate_options => '-u ntp -s -b',
            sync_hwclock    => true,
          }
        PUPPET
      end

      it 'applies idempotently with no errors' do
        apply_manifest(pp, catch_failures: true)
        apply_manifest(pp, catch_changes: true)
      end

      describe file('/etc/ntp/step-tickers') do
        its(:content) { is_expected.to match(%r{time1\.example\.com}) }
        its(:content) { is_expected.to match(%r{time2\.example\.com}) }
        its(:content) { is_expected.not_to match(%r{0\.pool\.ntp\.org}) }
      end

      describe file('/etc/sysconfig/ntpdate') do
        its(:content) { is_expected.to include('OPTIONS="-u ntp -s -b"') }
        its(:content) { is_expected.to include('SYNC_HWCLOCK=yes') }
      end
    end
  end
end
