# frozen_string_literal: true
# 우아복지관 시군구 · 시군구×시설종류 페이지 설정
require 'json'
require_relative 'hub_common'

module WooaHubSite
  class Generator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      file = File.join(site.source, '_rawdata/welfare.json')
      return unless File.exist?(file)

      raw = JSON.parse(File.read(file, encoding: 'utf-8'))
      items = raw.reject { |w| w['slug'].to_s.strip.empty? }.map do |w|
        year = w['estbDate'].to_s[0, 4].to_i
        { name: w['welfareName'], url: "/welfare/#{w['slug']}/", sido: w['sido_nm'], sido_slug: w['sido_nm'],
          city: w['sggu_nm'].to_s, cat: w['category'], cat_slug: WooaHub.slugify(w['category']), addr: w['addr'],
          phone: phone(w['tel']), lat: w['lat'], lng: w['lng'],
          extra: year > 1900 ? "#{year}년 설립" : '', raw: w }
      end

      builder = WooaHub::Builder.new(site, items, conf)
      n = builder.build
      # 시도 페이지(region/{시도}/)에 시군구 링크 목록 넣기
      site.pages.each do |page|
        sido = page.data['do_name']
        next unless sido && page.data['layout'] == 'region'

        cities = items.select { |i| i[:sido] == sido && sido != '세종' && WooaHub.valid_city?(i[:city]) }
        page.data['cities'] = cities.map { |i| i[:city] }.tally.sort.map do |city, count|
          { 'name' => city, 'count' => count, 'url' => builder.city_url(sido, city) }
        end
      end
      Jekyll.logger.info 'HubGenerator:', "시군구·종류 페이지 #{n}개"
    end

    private

    # 숫자만 있는 전화번호에 하이픈 넣기
    def phone(tel)
      d = tel.to_s.strip
      return d unless d =~ /\A\d{8,11}\z/

      return d.sub(/\A(\d{4})(\d{4})\z/, '\1-\2') if d.size == 8

      area = d.start_with?('02') ? 2 : 3
      "#{d[0, area]}-#{d[area...-4]}-#{d[-4..]}"
    end

    def conf
      {
        noun: '복지시설',
        cat_label: '시설 종류',
        source: '보건복지부·한국사회보장정보원 사회복지시설정보서비스, 가족센터·새일센터 공공데이터 기준입니다. 이용 대상·프로그램·운영시간은 방문 전 해당 시설에 확인하세요.',
        stats: method(:stats),
        sigungu_faq: method(:sigungu_faq),
        combo_faq: method(:combo_faq)
      }
    end

    def stats(list)
      lines = []
      corps = WooaHub.tally(list.map { |i| i[:raw]['corp'] }).first(3).select { |_, n| n >= 2 }
      lines << "여러 곳을 운영하는 법인·기관: #{corps.map { |c, n| "#{c} #{n}곳" }.join(', ')}" unless corps.empty?
      dated = list.select { |i| i[:raw]['estbDate'].to_s[0, 4].to_i > 1900 }
      if dated.size >= 2
        first = dated.min_by { |i| i[:raw]['estbDate'].to_s }
        last = dated.max_by { |i| i[:raw]['estbDate'].to_s }
        lines << "가장 먼저 설립된 곳: #{first[:name]} (#{first[:raw]['estbDate'][0, 4]}년)"
        lines << "가장 최근에 설립된 곳: #{last[:name]} (#{last[:raw]['estbDate'][0, 4]}년)"
      end
      return '' if lines.empty?

      %(<ul class="hub-facts">#{lines.map { |l| "<li>#{WooaHub.h(l)}</li>" }.join}</ul>)
    end

    def sigungu_faq(_sido, city, list, cats)
      [
        ["#{city}에는 복지시설이 몇 곳 있나요?", "이 사이트에서 확인되는 곳은 #{list.size}곳입니다. #{cats.first(4).map { |c, n| "#{c} #{n}곳" }.join(', ')}입니다."],
        ['복지시설은 누구나 이용할 수 있나요?', '시설 종류와 프로그램에 따라 연령·장애 여부·소득 등 이용 대상이 다릅니다. 방문 전에 전화로 확인하세요.'],
        ['어떤 지원을 받을 수 있는지 어디에 물어보나요?', '보건복지상담센터(국번 없이 129)나 가까운 읍면동 행정복지센터에서 안내받을 수 있습니다.']
      ]
    end

    def combo_faq(_sido, city, cat, list, near)
      names = list.first(5).map { |i| i[:name] }.join(', ')
      faq = [["#{city}의 #{WooaHub.josa(cat, '은', '는')} 몇 곳인가요?", "#{list.size}곳이 확인됩니다. #{names}#{list.size > 5 ? ' 등' : ''}입니다."]]
      unless near.empty?
        d, i = near.first
        faq << ["#{city} 밖에서 가까운 곳은 어디인가요?", "#{i[:sido]} #{i[:city]}의 #{i[:name]}이(가) #{city} 중심에서 직선거리 약 #{d.round(1)}km입니다."]
      end
      faq << ['이용 전에 무엇을 확인해야 하나요?', '이용 대상, 신청 서류, 비용, 대기 여부를 시설에 전화로 확인하세요.']
    end
  end
end
